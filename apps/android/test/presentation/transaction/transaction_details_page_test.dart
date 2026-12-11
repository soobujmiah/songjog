import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/transaction/transaction_details_page.dart';

void main() {
  for (final locale in AppLocale.values) {
    testWidgets('shares the selected sale without private cost in ${locale.name}', (
      tester,
    ) async {
      final transaction = TransactionRecord(
        id: 'sale-selected',
        type: TransactionType.sale,
        createdAt: DateTime(2026, 12, 11),
        paidMinor: 1000,
        paymentStatus: PaymentStatus.partial,
        lines: const [
          TransactionLine(
            id: 'line-selected',
            description: 'Sample item',
            quantity: 2,
            sellingPriceMinor: 1234,
            actualCostMinor: 678,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: TransactionDetailsPage(transaction: transaction, locale: locale),
        ),
      );
      await tester.tap(find.byTooltip(AppText.get(locale, 'share_receipt')));
      await tester.pumpAndSettle();

      final receipt = tester.widget<SelectableText>(find.byType(SelectableText));
      final text = receipt.data!;
      expect(text, contains('Sample item'));
      expect(text, contains(AppText.get(locale, 'product_price')));
      expect(text, contains(locale == AppLocale.bangla ? '৳২৪.৬৮' : 'BDT 24.68'));
      expect(text, contains(locale == AppLocale.bangla ? '১১/১২/২০২৬' : '11/12/2026'));
      expect(text, isNot(contains(locale == AppLocale.bangla ? '৳৬.৭৮' : 'BDT 6.78')));
      expect(text, isNot(contains('cada')));
    });
  }
}
