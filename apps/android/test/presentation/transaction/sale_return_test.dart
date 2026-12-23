import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/data/inventory/inventory_repository.dart';
import 'package:songjog/domain/models/product.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/transaction/transaction_details_page.dart';

class _FakeExportAdapter implements ExportFileAdapter {
  @override
  Future<String> save(ExportPayload payload) async => 'memory:/unused';

  @override
  Future<void> share(ExportPayload payload) async {}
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

class _NoShare implements ShareService {
  @override
  Future<bool> shareFile({required String path, required String mimeType, String? title}) async => true;
}

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);

  testWidgets('a return is taken from the sale, the money handed back, and stock comes back', (tester) async {
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final store = InMemoryStore();
    final repository = DefaultBusinessRepository(store);
    final inventory = InMemoryInventoryRepository();
    final services = AppServices(
      store: store,
      repository: repository,
      onboarding: OnboardingService(repository),
      diagnostics: DiagnosticCollector(),
      exportService: DefaultExportService(store: store, reportSource: _FixedReportSource()),
      diagnosticsReportSource: _FixedReportSource(),
      shareService: _NoShare(),
      exportFileAdapter: () async => _FakeExportAdapter(),
      appVersionLabel: '0.1.0 (1)',
      inventory: inventory,
    );
    await repository.saveProduct(const Product(id: 'soap', name: 'সাবান', sellingPriceMinor: 6000, costPriceMinor: 5000));
    await inventory.addMovement(InventoryMovement(id: 'in', productId: 'soap', quantity: 10, kind: InventoryMovementKind.received, at: DateTime(2026, 12, 1)));
    final sale = TransactionRecord(
      id: 'sale-1',
      type: TransactionType.sale,
      createdAt: DateTime(2026, 12, 20),
      paymentStatus: PaymentStatus.paid,
      paymentMethod: PaymentMethod.cash,
      paidMinor: 18000,
      lines: const [TransactionLine(id: 'l1', description: 'সাবান', quantity: 3, sellingPriceMinor: 6000, actualCostMinor: 5000)],
    );
    await repository.saveTransaction(sale);
    await inventory.recordSale(sale.id, {'soap': 3}, sale.createdAt);

    await tester.pumpWidget(MaterialApp(home: TransactionDetailsPage(transaction: sale, locale: locale, services: services)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open_sale_return')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('return_more_l1')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('return_reason')), 'মোড়ক ছেঁড়া');
    await tester.pump();
    expect(find.text(formatMoneyFor(6000)), findsWidgets);
    await tester.tap(find.byKey(const Key('return_save')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('return_take')).last);
    await tester.pumpAndSettle();

    final all = await repository.getTransactions();
    final ret = all.firstWhere((r) => r.type == TransactionType.returnTransaction);
    expect(ret.reference, 'sale-1');
    expect(ret.totalMinor, 6000);
    expect(ret.paidMinor, 6000);
    expect(ret.note, 'মোড়ক ছেঁড়া');
    expect((await inventory.getStock())['soap'], 8);
    expect(find.text(t('return_saved')), findsOneWidget);
    expect(find.textContaining(t('return_done')), findsWidgets);
    expect((await repository.getFinancialSummary())['sales'], 12000);
  });
}

String formatMoneyFor(int minor) => '৳${(minor ~/ 100).toString().split('').map((d) => '০১২৩৪৫৬৭৮৯'[int.parse(d)]).join()}';
