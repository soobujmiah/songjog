import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/cash/cash_close_screen.dart';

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

    testWidgets('count the drawer and see the gap in ${locale.name}', (tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final store = InMemoryStore();
      final services = _services(store);
      final today = DateTime(2026, 12, 23, 20);
      await services.repository.saveTransaction(TransactionRecord(
        id: 's1',
        type: TransactionType.sale,
        createdAt: DateTime(2026, 12, 23, 10),
        lines: const [TransactionLine(id: 'l1', description: 'চাল', quantity: 1, sellingPriceMinor: 50000)],
        paymentMethod: PaymentMethod.cash,
        paidMinor: 50000,
        paymentStatus: PaymentStatus.paid,
      ));

      await tester.pumpWidget(MaterialApp(home: CashCloseScreen(services: services, locale: locale, today: today)));
      await tester.pumpAndSettle();
      expect(find.text(t('cash_today')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('cash_opening')), '1000');
      await tester.pump();
      final expected = tester.widget<Text>(find.byKey(const Key('cash_expected_value'))).data;
      expect(expected, locale == AppLocale.bangla ? '৳১৫০০' : 'BDT 1500');

      await tester.enterText(find.byKey(const Key('cash_counted')), '1450');
      await tester.pump();
      final shortText = t('cash_short').replaceFirst('{amount}', locale == AppLocale.bangla ? '৳৫০' : 'BDT 50');
      expect(tester.widget<Text>(find.byKey(const Key('cash_difference'))).data, shortText);

      await tester.tap(find.byKey(const Key('cash_save')));
      await tester.pumpAndSettle();
      final saved = await services.cashClose.history();
      expect(saved.single.countedMinor, 145000);
      expect(saved.single.differenceMinor, -5000);
      expect(find.text(t('cash_recount_button')), findsOneWidget);
      expect(find.text(t('cash_history')), findsOneWidget);
    });
  }
}
