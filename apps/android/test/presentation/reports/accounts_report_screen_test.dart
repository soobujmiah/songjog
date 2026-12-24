import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/institution/institution_repository.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/institution_records.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/reports/accounts_report_screen.dart';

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

TransactionRecord _tx(String id, TransactionType type, DateTime at, int minor, {String? category}) =>
    TransactionRecord(
      id: id,
      type: type,
      createdAt: at,
      category: category,
      paymentStatus: PaymentStatus.paid,
      paidMinor: minor,
      lines: [TransactionLine(id: '$id-1', description: 'x', quantity: 1, sellingPriceMinor: minor)],
    );

void main() {
  final now = DateTime(2026, 11, 20, 12);

  Future<AppServices> build() async {
    final store = InMemoryStore();
    final repository = DefaultBusinessRepository(store);
    final institution = InMemoryInstitutionRepository();
    final services = AppServices(
      store: store,
      repository: repository,
      onboarding: OnboardingService(repository),
      diagnostics: DiagnosticCollector(),
      exportService: DefaultExportService(store: store, reportSource: _FixedReportSource()),
      diagnosticsReportSource: _FixedReportSource(),
      shareService: _NoopShareService(),
      exportFileAdapter: () async => _FakeExportAdapter(),
      appVersionLabel: '0.1.0 (1)',
      institution: institution,
    );
    await store.saveTransaction(_tx('s1', TransactionType.sale, DateTime(2026, 11, 3), 100000));
    await store.saveTransaction(
      _tx('e1', TransactionType.expense, DateTime(2026, 11, 4), 30000, category: 'rent'),
    );
    await store.saveTransaction(
      _tx('e2', TransactionType.expense, DateTime(2026, 11, 5), 150000, category: 'custom:Generator'),
    );
    await store.saveTransaction(_tx('s0', TransactionType.sale, DateTime(2026, 10, 3), 70000));
    await institution.addCollection(Collection(
      id: 'c1',
      personId: 'p1',
      amountMinor: 20000,
      purpose: 'fee',
      method: CollectionMethod.cash,
      createdAt: DateTime(2026, 11, 6),
    ));
    return services;
  }

  for (final locale in AppLocale.values) {
    String t(String key) => AppText.get(locale, key);

    testWidgets('shows the month, moves between periods and shows loss in ${locale.name}', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final services = await build();
      await tester.pumpWidget(MaterialApp(home: AccountsReportScreen(services: services, locale: locale, now: now)));
      await tester.pumpAndSettle();

      final money = locale == AppLocale.bangla ? '৳৬০০' : 'BDT 600';
      expect(find.text('${t('month_11')} ${locale == AppLocale.bangla ? '২০২৬' : '2026'}'), findsOneWidget);
      // Income 1,200 (sale + fee) less expenses 1,800 is a loss of 600.
      expect(find.text(t('report_loss')), findsOneWidget);
      expect(find.text(money), findsOneWidget);
      expect(find.text(t('expense_head_rent')), findsOneWidget);
      expect(find.text('Generator'), findsOneWidget);
      expect(find.text(t('income_source_collections')), findsOneWidget);

      await tester.tap(find.byTooltip(t('report_previous')));
      await tester.pumpAndSettle();
      expect(find.text(t('report_profit')), findsOneWidget);
      expect(find.text(locale == AppLocale.bangla ? '৳৭০০' : 'BDT 700'), findsWidgets);

      await tester.tap(find.text(t('report_period_quarter')));
      await tester.pumpAndSettle();
      // October to December: income 1,900 less expenses 1,800.
      expect(find.text(t('report_profit')), findsOneWidget);
      expect(find.text(locale == AppLocale.bangla ? '৳১০০' : 'BDT 100'), findsOneWidget);
    });
  }

  testWidgets('a period with nothing recorded says so', (tester) async {
    final services = await build();
    await tester.pumpWidget(MaterialApp(
      home: AccountsReportScreen(services: services, locale: AppLocale.english, now: DateTime(2026, 5, 2)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Nothing recorded in this period'), findsOneWidget);
  });
}
