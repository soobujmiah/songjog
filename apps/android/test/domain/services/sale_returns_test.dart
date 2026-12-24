import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:songjog/domain/services/financial_summary.dart';
import 'package:songjog/domain/services/sale_returns.dart';

void main() {
  final sale = TransactionRecord(
    id: 's1',
    type: TransactionType.sale,
    createdAt: DateTime(2026, 12, 20),
    paymentStatus: PaymentStatus.partial,
    paidMinor: 20000,
    lines: const [
      TransactionLine(id: 'a', description: 'চাল', quantity: 4, sellingPriceMinor: 7000, actualCostMinor: 6000),
      TransactionLine(id: 'b', description: 'তেল', quantity: 1, sellingPriceMinor: 18000, actualCostMinor: 17000),
      TransactionLine(id: 'd', description: 'ছাড়', quantity: 1, sellingPriceMinor: -4600, actualCostMinor: 0),
    ],
  );
  // Gross 46000, discount 4600 (10%), total 41400, paid 20000, owed 21400.

  test('a return shares the discount, comes off dues first and refunds the rest', () {
    final plan = planReturn(sale, const [], {'a': 2}, discountLabel: 'ছাড়ের অংশ');
    // 2 × 7000 = 14000, less 10% = 12600, all against the 21400 still owed.
    expect(plan.valueMinor, 12600);
    expect(plan.creditMinor, 12600);
    expect(plan.refundMinor, 0);

    final first = returnRecord(sale, plan, id: 'r1', at: DateTime(2026, 12, 21));
    final second = planReturn(sale, [first], {'a': 2, 'b': 1}, discountLabel: 'ছাড়ের অংশ');
    // 14000 + 18000 = 32000, less 3200 = 28800; 8800 still owed, 20000 back.
    expect(second.valueMinor, 28800);
    expect(second.creditMinor, 8800);
    expect(second.refundMinor, 20000);
  });

  test('more than was sold, or already returned, is refused', () {
    expect(() => planReturn(sale, const [], {'a': 5}, discountLabel: 'x'), throwsArgumentError);
    final first = returnRecord(sale, planReturn(sale, const [], {'b': 1}, discountLabel: 'x'), id: 'r1', at: DateTime(2026, 12, 21));
    expect(returnableLines(sale, [first]).firstWhere((l) => l.line.id == 'b').remaining, 0);
    expect(() => planReturn(sale, [first], {'b': 1}, discountLabel: 'x'), throwsArgumentError);
  });

  test('the summary takes a return off sales, profit and dues', () {
    final ret = returnRecord(sale, planReturn(sale, const [], {'a': 2}, discountLabel: 'x'), id: 'r1', at: DateTime(2026, 12, 21));
    final summary = summarizeTransactions([sale, ret]);
    expect(summary['sales'], 41400 - 12600);
    expect(summary['outstandingDues'], 21400 - 12600);
    // Sale profit 4×1000 + 1000 − 4600 = 400; return profit 2×1000 − 1400 = 600.
    expect(summary['grossProfit'], 400 - 600);
  });
}
