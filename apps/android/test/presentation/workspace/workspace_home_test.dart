import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/sale/sale_entry_screen.dart';
import 'package:songjog/presentation/product/product_list_screen.dart';
import 'package:songjog/presentation/workspace/workspace_home_page.dart';

class _FakeExportAdapter implements ExportFileAdapter {
  @override
  Future<String> save(ExportPayload payload) async => 'memory:/unused';

  @override
  Future<void> share(ExportPayload payload) async {}
}

class _NoopShareService implements ShareService {
  @override
  Future<bool> shareFile({
    required String path,
    required String mimeType,
    String? title,
  }) async => true;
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

class _FailOnceSummaryStore extends InMemoryStore {
  bool fail = true;

  @override
  Future<Map<String, dynamic>> getFinancialSummary({DateTime? from, DateTime? to}) async {
    if (fail) {
      fail = false;
      throw StateError('private database detail');
    }
    return super.getFinancialSummary(from: from, to: to);
  }
}

void main() {
  const locale = AppLocale.bangla;

  String t(String key) => AppText.get(locale, key);

  setUp(() {
    // The dashboard's figures are tiles now; a phone-height screen keeps the
    // recent list in view.
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.implicitView!;
    view.physicalSize = const Size(1080, 3600);
    view.devicePixelRatio = 2;
    addTearDown(view.reset);
  });

  late InMemoryStore store;
  late AppServices services;

  Future<AppServices> buildServices({InMemoryStore? customStore}) async {
    store = customStore ?? InMemoryStore();
    final repository = DefaultBusinessRepository(store);
    final collector = DiagnosticCollector();
    services = AppServices(
      store: store,
      repository: repository,
      onboarding: OnboardingService(repository),
      diagnostics: collector,
      exportService: DefaultExportService(
        store: store,
        reportSource: _FixedReportSource(),
      ),
      diagnosticsReportSource: _FixedReportSource(),
      shareService: _NoopShareService(),
      exportFileAdapter: () async => _FakeExportAdapter(),
      appVersionLabel: '0.1.0 (1)',
    );
    return services;
  }

  Future<void> pumpHome(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: WorkspaceHomePage(services: services, locale: locale),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> seedWorkspace() async {
    await store.saveBusinessProfile(
      const BusinessProfile(
        id: 'p1',
        name: 'Demo Shop',
        workspaceKind: WorkspaceKind.business,
        businessType: BusinessType.retail,
      ),
    );
  }

  testWidgets('empty workspace shows the smart empty state', (tester) async {
    await buildServices();
    await seedWorkspace();
    await pumpHome(tester);

    expect(find.text(t('no_transactions')), findsOneWidget);
    expect(find.text(t('no_transactions_hint')), findsOneWidget);
    // new_sale appears on both the FAB label and the action bar row
    expect(find.text(t('new_sale')), findsNWidgets(2));
    expect(find.text('Demo Shop'), findsOneWidget);
  });

  testWidgets('recent transactions show totals, due and status', (
    tester,
  ) async {
    await buildServices();
    await seedWorkspace();
    await store.saveTransaction(
      TransactionRecord(
        id: 't1',
        type: TransactionType.sale,
        createdAt: DateTime(2026, 8, 26),
        paymentStatus: PaymentStatus.partial,
        paidMinor: 30000,
        lines: const [
          TransactionLine(
            id: 'l1',
            description: 'Mouse',
            quantity: 1,
            sellingPriceMinor: 55000,
          ),
          TransactionLine(
            id: 'l2',
            description: 'Windows setup',
            quantity: 1,
            sellingPriceMinor: 85000,
          ),
        ],
      ),
    );
    await pumpHome(tester);

    expect(find.text('Mouse'), findsOneWidget);
    expect(
      find.textContaining(t('more_lines').replaceFirst('{count}', '১')),
      findsOneWidget,
    );
    // Total ৳১৪০০, due ৳১১০০ in Bangla mode (Bangla numerals).
    expect(find.text('৳১৪০০'), findsOneWidget);
    expect(find.text('${t('due')}: ৳১১০০'), findsOneWidget);
    expect(find.text(t('partial_status')), findsOneWidget);
  });

  testWidgets('new sale opens the sale entry screen', (tester) async {
    await buildServices();
    await seedWorkspace();
    await pumpHome(tester);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.byType(SaleEntryScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(SaleEntryScreen), findsNothing);
    expect(find.text(t('no_transactions')), findsOneWidget);
  });
  for (final testLocale in AppLocale.values) {
    for (final scenario in [
      (size: const Size(320, 720), scale: 1.5),
      (size: const Size(1024, 768), scale: 1.0),
    ]) {
      testWidgets('workspace actions adapt for ${testLocale.name} ${scenario.size} scale ${scenario.scale}', (tester) async {
        tester.view.physicalSize = scenario.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final semantics = tester.ensureSemantics();
        await buildServices();
        await seedWorkspace();
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scenario.scale)),
              child: child!,
            ),
            home: WorkspaceHomePage(services: services, locale: testLocale),
          ),
        );
        await tester.pumpAndSettle();
        final label = AppText.get(testLocale, 'products');
        final productLabel = find.text(label);
        // The figures sit in tiles above the actions; on a small, enlarged
        // screen the actions are further down and built only when scrolled to.
        await tester.scrollUntilVisible(productLabel, 200, scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();
        final action = find.ancestor(of: productLabel, matching: find.byType(InkWell)).first;
        // Bring the whole button into view, not just its label, so the tap
        // lands on it and not on the app bar above.
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        final size = tester.getSize(action);
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
        try {
          final node = tester.getSemantics(action);
          expect(node.label, contains(label));
          expect(node.flagsCollection.isButton, isTrue);
          expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        } finally {
          semantics.dispose();
        }
        expect(tester.takeException(), isNull);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(find.byType(ProductListScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final language in AppLocale.values) {
    testWidgets('expense can be saved and appears in dashboard in ${language.name}', (tester) async {
      await buildServices();
      await seedWorkspace();
      await tester.pumpWidget(MaterialApp(home: WorkspaceHomePage(services: services, locale: language)));
      await tester.pumpAndSettle();
      final expenseAction = find.text(AppText.get(language, 'new_expense'));
      await tester.ensureVisible(expenseAction);
      await tester.pumpAndSettle();
      await tester.tap(expenseAction);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text, '1');
      await tester.tap(find.text(AppText.get(language, 'expense_head_rent')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Rent');
      await tester.enterText(find.byType(TextField).at(2), '125.50');
      await tester.pumpAndSettle();
      final save = find.text(AppText.get(language, 'save_expense'));
      await tester.scrollUntilVisible(
        save,
        200,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      final expense = (await store.loadTransactions()).single;
      expect(expense.type, TransactionType.expense);
      expect(expense.totalMinor, 12550);
      expect(expense.paidMinor, 12550);
      expect(expense.paymentStatus, PaymentStatus.paid);
      expect(expense.category, 'rent');
      expect((await store.getFinancialSummary())['expenses'], 12550);
      expect(find.text(language == AppLocale.bangla ? '৳১২৫.৫০' : 'BDT 125.50'), findsWidgets);
    });
  }

  testWidgets('dashboard includes older outstanding sale balances', (tester) async {
    await buildServices();
    await seedWorkspace();
    await store.saveTransaction(TransactionRecord(
      id: 'old-sale', type: TransactionType.sale,
      createdAt: DateTime.now().subtract(const Duration(days: 4)),
      paymentStatus: PaymentStatus.unpaid, paidMinor: 0,
      lines: const [TransactionLine(id: 'old-line', description: 'Item', quantity: 1, sellingPriceMinor: 12300)],
    ));
    await pumpHome(tester);
    expect(find.text('৳১২৩'), findsWidgets);
    expect(find.text(t('dashboard_dues_hint')), findsOneWidget);
  });

  testWidgets('dashboard shows retry without exposing storage error', (tester) async {
    await buildServices(customStore: _FailOnceSummaryStore());
    await seedWorkspace();
    await pumpHome(tester);
    expect(find.text(t('dashboard_load_failed')), findsOneWidget);
    expect(find.textContaining('private database detail'), findsNothing);
    expect(tester.widget<FloatingActionButton>(find.byType(FloatingActionButton)).onPressed, isNull);
    await tester.tap(find.text(t('retry')));
    await tester.pumpAndSettle();
    expect(find.text(t('dashboard_load_failed')), findsNothing);
    expect(find.text(t('no_transactions')), findsOneWidget);
  });

}
