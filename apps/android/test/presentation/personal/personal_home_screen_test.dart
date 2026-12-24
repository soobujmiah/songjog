import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/personal_book.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/common/ui_kit.dart';
import 'package:songjog/presentation/personal/personal_home_screen.dart';

class _Report implements DiagnosticReportSource {
  @override
  DiagnosticReport build() => DiagnosticReport(
        appVersion: '0.1.0',
        buildNumber: '1',
        platform: 'android',
        deviceModel: 'test',
        osVersion: '16',
        locale: 'bn',
        runtimeMode: 'test',
        events: const [],
      );
}

class _Exports implements ExportFileAdapter {
  @override
  Future<String> save(ExportPayload payload) async => 'memory:/${payload.filename}';

  @override
  Future<void> share(ExportPayload payload) async {}
}

class _Share implements ShareService {
  @override
  Future<bool> shareFile({required String path, required String mimeType, String? title}) async => true;
}

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);
  late AppServices services;

  setUp(() {
    final store = InMemoryStore();
    final repository = DefaultBusinessRepository(store);
    services = AppServices(
      store: store,
      repository: repository,
      onboarding: OnboardingService(repository),
      diagnostics: DiagnosticCollector(),
      exportService: DefaultExportService(store: store, reportSource: _Report()),
      diagnosticsReportSource: _Report(),
      shareService: _Share(),
      exportFileAdapter: () async => _Exports(),
      appVersionLabel: '0.1.0 (1)',
    );
  });

  testWidgets('a spending entry lowers the cash balance and shows by category', (tester) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: PersonalHomeScreen(services: services, locale: locale, clock: () => DateTime(2026, 12, 15, 10)),
    ));
    await tester.pumpAndSettle();
    expect(find.text(t('pacc_cash')), findsWidgets);

    await tester.tap(find.byKey(const Key('personal_add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pentry_amount')), '250');
    await tester.tap(find.byKey(Key('pcat_${t('pcat_food')}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pentry_save')));
    await tester.pumpAndSettle();

    final book = await services.personalBook();
    expect(book.entries.single.kind, MoneyKind.expense);
    expect(book.balanceOf('cash'), -25000);
    expect(find.text(formatMoney(25000, locale)), findsWidgets);
    expect(find.text(t('pcat_food')), findsWidgets);

    await tester.tap(find.text(t('ptab_debts')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pdebt_lend')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pdebt_person')), 'রাফি');
    await tester.enterText(find.byKey(const Key('pdebt_amount')), '1000');
    await tester.tap(find.byKey(const Key('pdebt_save')));
    await tester.pumpAndSettle();
    expect(find.text('রাফি'), findsOneWidget);
    expect((await services.personalBook()).debts.single.lent, isTrue);
  });
}
