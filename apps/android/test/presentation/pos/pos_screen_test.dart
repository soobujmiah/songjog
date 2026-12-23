import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/inventory/inventory_repository.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/models/customer.dart';
import 'package:songjog/domain/models/loyalty.dart';
import 'package:songjog/domain/models/product.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/common/ui_kit.dart';
import 'package:songjog/presentation/pos/pos_screen.dart';
import 'package:songjog/presentation/documents/receipt_documents.dart';
import 'package:songjog/presentation/pos/receipt_screen.dart';

class _MemoryExportAdapter implements ExportFileAdapter {
  final saved = <ExportPayload>[];

  @override
  Future<String> save(ExportPayload payload) async {
    saved.add(payload);
    return 'memory:/${payload.filename}';
  }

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

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);

  late AppServices services;
  late DefaultBusinessRepository repository;
  late InMemoryInventoryRepository inventory;
  late _MemoryExportAdapter exports;

  setUp(() async {
    final store = InMemoryStore();
    repository = DefaultBusinessRepository(store);
    inventory = InMemoryInventoryRepository();
    exports = _MemoryExportAdapter();
    services = AppServices(
      store: store,
      repository: repository,
      onboarding: OnboardingService(repository),
      diagnostics: DiagnosticCollector(),
      exportService: DefaultExportService(store: store, reportSource: _FixedReportSource()),
      diagnosticsReportSource: _FixedReportSource(),
      shareService: _NoopShareService(),
      exportFileAdapter: () async => exports,
      appVersionLabel: '0.1.0 (1)',
      inventory: inventory,
    );
    await store.saveBusinessProfile(const BusinessProfile(
      id: 'p1',
      name: 'রহিম স্টোর',
      workspaceKind: WorkspaceKind.business,
      businessType: BusinessType.generalShop,
    ));
    await repository.saveProduct(const Product(id: 'soap', name: 'সাবান', sellingPriceMinor: 4500, costPriceMinor: 3800));
    await repository.saveProduct(const Product(id: 'rice', name: 'চাল', sellingPriceMinor: 7000, barcode: '8901234567890'));
    await inventory.addMovement(InventoryMovement(
        id: 'r1', productId: 'soap', quantity: 2, kind: InventoryMovementKind.received, at: DateTime(2026, 12, 1)));
  });

  testWidgets('tapping products fills the cart, the sale saves with cost and takes stock', (tester) async {
    await tester.pumpWidget(MaterialApp(home: PosScreen(services: services, locale: locale)));
    await tester.pumpAndSettle();

    final soap = find.textContaining('সাবান ·');
    await tester.tap(soap);
    await tester.pump();
    await tester.tap(soap);
    await tester.pump();
    // Only two in stock: a third tap is refused.
    await tester.tap(soap);
    await tester.pump();
    expect(find.text(t('pos_stock_limit').replaceFirst('{count}', '২')), findsOneWidget);
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('চাল ·'));
    await tester.pumpAndSettle();

    expect(find.text(formatMoney(16000, locale)), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, t('amount_paid')), '২০০');
    await tester.pumpAndSettle();
    expect(find.text('${t('change_due')}: ${formatMoney(4000, locale)}'), findsOneWidget);

    final complete = find.byKey(const Key('pos_complete'));
    await tester.ensureVisible(complete);
    await tester.pumpAndSettle();
    await tester.tap(complete);
    await tester.pumpAndSettle();

    expect(find.byType(ReceiptScreen), findsOneWidget);
    final sale = (await repository.getTransactions()).single;
    expect(sale.type, TransactionType.sale);
    expect(sale.totalMinor, 16000);
    expect(sale.paymentStatus, PaymentStatus.paid);
    expect(sale.lines.firstWhere((l) => l.description == 'সাবান').actualCostMinor, 3800);
    expect((await inventory.getStock())['soap'], 0);

    await tester.tap(find.text(t('receipt_open')));
    await tester.pumpAndSettle();
    expect(find.byType(SaleReceiptPage), findsOneWidget);
    expect(find.text('রহিম স্টোর'), findsOneWidget);
    expect(find.textContaining(receiptNumberText(sale.id, locale)), findsOneWidget);
    expect(find.byKey(const Key('document_share_pdf')), findsOneWidget);
  });

  testWidgets('paying less leaves the rest as due', (tester) async {
    await tester.pumpWidget(MaterialApp(home: PosScreen(services: services, locale: locale)));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('চাল ·'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, t('amount_paid')), '50');
    await tester.pumpAndSettle();
    expect(find.text('${t('due')}: ${formatMoney(2000, locale)}'), findsOneWidget);

    final complete = find.byKey(const Key('pos_complete'));
    await tester.ensureVisible(complete);
    await tester.pumpAndSettle();
    await tester.tap(complete);
    await tester.pumpAndSettle();
    final sale = (await repository.getTransactions()).single;
    expect(sale.paymentStatus, PaymentStatus.partial);
    expect(sale.dueMinor, 2000);
  });

  testWidgets('a scanned barcode adds the product and a discount comes off the total and the profit', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: PosScreen(services: services, locale: locale)));
    await tester.pumpAndSettle();

    // A scanner types the code and presses Enter; Bangla digits work too.
    await tester.enterText(find.byKey(const Key('pos_search')), '৮৯০১২৩৪৫৬৭৮৯০');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('চাল'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('pos_search'))).controller!.text, isEmpty);

    await tester.enterText(find.byKey(const Key('pos_search')), '0000');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text(t('pos_code_not_found')), findsOneWidget);
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).hideCurrentSnackBar();
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('pos_discount')), '100');
    await tester.pumpAndSettle();
    expect(find.text(t('pos_discount_invalid')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('pos_discount')), '10');
    await tester.pumpAndSettle();
    expect(find.text(formatMoney(6000, locale)), findsOneWidget);

    await tester.tap(find.text('%'));
    await tester.pumpAndSettle();
    expect(find.text(formatMoney(6300, locale)), findsOneWidget);

    await tester.tap(find.byKey(const Key('pos_complete')));
    await tester.pumpAndSettle();
    final sale = (await repository.getTransactions()).single;
    expect(sale.totalMinor, 6300);
    expect(sale.paidMinor, 6300);
    final discount = sale.lines.singleWhere((l) => l.description == t('pos_discount_line'));
    expect(discount.sellingPriceMinor, -700);
    expect(discount.actualCostMinor, 0);
  });

  testWidgets('a chosen customer uses points at the counter and earns new ones', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await services.saveLoyaltyRule(const LoyaltyRule(enabled: true, takaPerPoint: 50, pointValueMinor: 100));
    await repository.saveCustomer(const Customer(id: 'c1', name: 'করিম', phone: '01711000000'));
    await services.loyalty.add(LoyaltyEntry(id: 'seed', customerId: 'c1', points: 20, at: DateTime(2026, 12, 1)));

    await tester.pumpWidget(MaterialApp(home: PosScreen(services: services, locale: locale)));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('চাল ·'));
    await tester.tap(find.textContaining('চাল ·'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_customer')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('customer_picker_query')), 'করি');
    await tester.pumpAndSettle();
    await tester.tap(find.text('করিম'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos_use_points')));
    await tester.pumpAndSettle();
    // 2 × ৳70 = ৳140, less 20 points (৳20) = ৳120.
    expect(find.text(formatMoney(12000, locale)), findsWidgets);
    final complete = find.byKey(const Key('pos_complete'));
    await tester.ensureVisible(complete);
    await tester.tap(complete);
    await tester.pumpAndSettle();

    final sale = (await repository.getTransactions()).single;
    expect(sale.customerId, 'c1');
    expect(sale.totalMinor, 12000);
    expect(sale.lines.last.description, t('pos_points_line'));
    // 20 used, then ৳120 / ৳50 = 2 earned.
    expect(await services.loyalty.balance('c1'), 2);
  });

  test('the points rule earns, values and survives storage', () {
    const rule = LoyaltyRule(enabled: true, takaPerPoint: 100, pointValueMinor: 50);
    expect(rule.pointsFor(25000), 2);
    expect(rule.valueOf(3), 150);
    expect(rule.pointsForValue(120), 3);
    expect(LoyaltyRule.decode(rule.encode()).pointValueMinor, 50);
    expect(const LoyaltyRule().pointsFor(100000), 0);
    expect(LoyaltyRule.decode('broken').enabled, isFalse);
  });
}
