import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/product.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/data/local/sqlite_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:songjog/presentation/product/product_list_screen.dart';

class _FakeExportAdapter implements ExportFileAdapter {
  @override
  Future<String> save(ExportPayload payload) async => 'memory:/unused';

  @override
  Future<void> share(ExportPayload payload) async {}
}

class _NoopShareService implements ShareService {
  @override
  Future<bool> shareFile({required String path, required String mimeType, String? title}) async => true;
}

class _FixedReportSource implements DiagnosticReportSource {
  @override
  DiagnosticReport build() => DiagnosticReport(
        appVersion: '0.1.0',
        buildNumber: '1',
        platform: 'android',
        deviceModel: 'test-device',
        osVersion: '16',
        locale: 'bn',
        runtimeMode: 'test',
        events: const [],
      );
}

AppServices _services(InMemoryStore store) {
  final repository = DefaultBusinessRepository(store);
  return AppServices(
    store: store,
    repository: repository,
    onboarding: OnboardingService(repository),
    diagnostics: DiagnosticCollector(),
    exportService: DefaultExportService(store: store, reportSource: _FixedReportSource()),
    diagnosticsReportSource: _FixedReportSource(),
    shareService: _NoopShareService(),
    exportFileAdapter: () async => _FakeExportAdapter(),
    appVersionLabel: '0.1.0 (1)',
  );
}

void main() {
  for (final locale in AppLocale.values) {
    String t(String key) => AppText.get(locale, key);

    testWidgets('add a product with a barcode, refuse a duplicate, and edit it in ${locale.name}', (tester) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final store = InMemoryStore();
      final services = _services(store);
      await services.repository.saveProduct(
        const Product(id: 'p1', name: 'সাবান', sellingPriceMinor: 4500, barcode: '111'),
      );
      await tester.pumpWidget(MaterialApp(home: ProductListScreen(services: services, locale: locale)));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('product_save')));
      await tester.pumpAndSettle();
      expect(find.text(t('product_name_required')), findsOneWidget);
      expect(find.text(t('product_price_required')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('product_name_field')), 'চাল');
      await tester.enterText(find.byKey(const Key('product_price_field')), '৭০');
      await tester.enterText(find.byKey(const Key('product_barcode_field')), '১১১');
      await tester.tap(find.byKey(const Key('product_save')));
      await tester.pumpAndSettle();
      expect(find.text(t('product_barcode_taken')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('product_barcode_field')), '২২২');
      await tester.tap(find.byKey(const Key('product_save')));
      await tester.pumpAndSettle();
      final rice = (await services.repository.getProducts()).firstWhere((p) => p.name == 'চাল');
      expect(rice.sellingPriceMinor, 7000);
      expect(rice.barcode, '222');

      await tester.tap(find.text('চাল'));
      await tester.pumpAndSettle();
      expect(find.text('${t('product_barcode')}: 222'), findsOneWidget);
      await tester.tap(find.byKey(const Key('product_edit')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('product_price_field')), '75');
      await tester.tap(find.byKey(const Key('product_save')));
      await tester.pumpAndSettle();
      final edited = await services.repository.getProduct(rice.id);
      expect(edited?.sellingPriceMinor, 7500);
      expect(edited?.barcode, '222');
      expect((await services.repository.getProducts()).length, 2);
    });
  }

  test('sqlite keeps a product barcode', () async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('songjog_product_');
    final store = await SqliteStore.open(databasePath: '${dir.path}/songjog.db', factory: databaseFactoryFfiNoIsolate);
    addTearDown(() async {
      await store.close();
      await dir.delete(recursive: true);
    });
    await store.saveProduct(const Product(id: 'p1', name: 'চাল', sellingPriceMinor: 7000, barcode: '8901234567890'));
    expect((await store.getProduct('p1'))?.barcode, '8901234567890');
    expect((await store.getProducts()).single.barcode, '8901234567890');
  });
}
