import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/institution_records.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:songjog/domain/services/accounts_report.dart';

TransactionRecord _tx(String id, TransactionType type, DateTime at, int minor, {String? category}) =>
    TransactionRecord(
      id: id,
      type: type,
      createdAt: at,
      category: category,
      lines: [TransactionLine(id: '$id-1', description: 'x', quantity: 1, sellingPriceMinor: minor)],
    );

void main() {
  group('periods', () {
    final at = DateTime(2026, 11, 15, 13);

    test('month, quarter, half year, year and fiscal year contain the date', () {
      expect(periodContaining(ReportPeriod.month, at).start, DateTime(2026, 11));
      expect(periodContaining(ReportPeriod.month, at).end, DateTime(2026, 12));
      expect(periodContaining(ReportPeriod.quarter, at).start, DateTime(2026, 10));
      expect(periodContaining(ReportPeriod.quarter, at).end, DateTime(2027));
      expect(periodContaining(ReportPeriod.halfYear, at).start, DateTime(2026, 7));
      expect(periodContaining(ReportPeriod.halfYear, DateTime(2026, 3)).end, DateTime(2026, 7));
      expect(periodContaining(ReportPeriod.year, at).start, DateTime(2026));
      expect(periodContaining(ReportPeriod.fiscalYear, at).start, DateTime(2026, 7));
      expect(periodContaining(ReportPeriod.fiscalYear, at).end, DateTime(2027, 7));
      expect(periodContaining(ReportPeriod.fiscalYear, DateTime(2027, 6, 30)).start, DateTime(2026, 7));
    });

    test('shifting moves whole periods across year ends', () {
      final december = periodContaining(ReportPeriod.month, DateTime(2026, 12, 31));
      expect(december.shift(1).start, DateTime(2027, 1));
      expect(december.shift(-12).start, DateTime(2025, 12));
      final q1 = periodContaining(ReportPeriod.quarter, DateTime(2027, 2));
      expect(q1.shift(-1), periodContaining(ReportPeriod.quarter, DateTime(2026, 11)));
      final fy = periodContaining(ReportPeriod.fiscalYear, DateTime(2027, 1));
      expect(fy.shift(-1).start, DateTime(2025, 7));
    });

    test('the end is exclusive', () {
      final range = periodContaining(ReportPeriod.month, DateTime(2026, 11));
      expect(range.contains(DateTime(2026, 11, 30, 23, 59)), isTrue);
      expect(range.contains(DateTime(2026, 12)), isFalse);
    });
  });

  group('expense heads', () {
    test('old, unknown and blank heads report as other; typed heads keep their name', () {
      final at = DateTime(2026, 11, 1);
      expect(ExpenseHeads.of(_tx('a', TransactionType.expense, at, 1)), ExpenseHeads.other);
      expect(ExpenseHeads.of(_tx('b', TransactionType.expense, at, 1, category: 'rent')), 'rent');
      expect(ExpenseHeads.of(_tx('c', TransactionType.expense, at, 1, category: 'bogus')), ExpenseHeads.other);
      expect(ExpenseHeads.of(_tx('d', TransactionType.expense, at, 1, category: 'custom:  ')), ExpenseHeads.other);
      final typed = ExpenseHeads.custom('Generator fuel');
      expect(ExpenseHeads.of(_tx('e', TransactionType.expense, at, 1, category: typed)), typed);
      expect(ExpenseHeads.customName(typed), 'Generator fuel');
    });
  });

  test('one report combines shop sales, institution collections and expenses', () {
    final nov = DateTime(2026, 11, 10);
    final entries = [
      ...entriesFromTransactions([
        _tx('s1', TransactionType.sale, nov, 100000),
        _tx('s2', TransactionType.serviceSale, nov, 20000),
        _tx('e1', TransactionType.expense, nov, 30000, category: 'rent'),
        _tx('e2', TransactionType.expense, nov, 5000, category: 'daily'),
        _tx('e3', TransactionType.expense, nov, 7000),
        _tx('p1', TransactionType.purchase, nov, 40000),
        _tx('old', TransactionType.sale, DateTime(2026, 10, 31), 999999),
      ]),
      ...entriesFromCollections([
        Collection(
          id: 'c1',
          personId: 'p',
          amountMinor: 50000,
          purpose: 'fee',
          method: CollectionMethod.cash,
          createdAt: nov,
        ),
        Collection(
          id: 'c2',
          personId: 'p',
          amountMinor: -10000,
          purpose: 'refund',
          method: CollectionMethod.cash,
          createdAt: nov,
        ),
      ]),
    ];
    final report = buildAccountsReport(entries, periodContaining(ReportPeriod.month, nov));
    expect(report.incomeMinor, 160000);
    expect(report.incomeBySource, {
      IncomeSource.sales: 100000,
      IncomeSource.serviceSales: 20000,
      IncomeSource.collections: 40000,
    });
    expect(report.expensesMinor, 42000);
    expect(report.expensesByHead.keys.toList(), ['rent', 'other', 'daily']);
    expect(report.purchasesMinor, 40000);
    expect(report.netMinor, 78000);
    expect(report.isEmpty, isFalse);

    final quarter = buildAccountsReport(entries, periodContaining(ReportPeriod.quarter, nov));
    expect(quarter.incomeMinor, 160000 + 999999);

    final empty = buildAccountsReport(entries, periodContaining(ReportPeriod.month, DateTime(2026, 9)));
    expect(empty.isEmpty, isTrue);
    expect(empty.netMinor, 0);
  });
}
