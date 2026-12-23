import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/personal_book.dart';

void main() {
  final book = PersonalBook(
    accounts: const [
      MoneyAccount(id: 'cash', name: 'Cash', openingMinor: 100000),
      MoneyAccount(id: 'bank', name: 'Bank'),
    ],
    entries: [
      MoneyEntry(id: '1', kind: MoneyKind.income, amountMinor: 500000, accountId: 'bank', category: 'Salary', at: DateTime(2026, 12, 1)),
      MoneyEntry(id: '2', kind: MoneyKind.expense, amountMinor: 30000, accountId: 'cash', category: 'Food', at: DateTime(2026, 12, 3)),
      MoneyEntry(id: '3', kind: MoneyKind.expense, amountMinor: 120000, accountId: 'bank', category: 'Rent', at: DateTime(2026, 12, 5)),
      MoneyEntry(id: '4', kind: MoneyKind.transfer, amountMinor: 50000, accountId: 'bank', toAccountId: 'cash', at: DateTime(2026, 12, 6)),
      MoneyEntry(id: '5', kind: MoneyKind.expense, amountMinor: 9999, accountId: 'cash', category: 'Food', at: DateTime(2026, 11, 30)),
    ],
  );

  test('balances follow income, spending and transfers', () {
    expect(book.balanceOf('cash'), 100000 - 30000 + 50000 - 9999);
    expect(book.balanceOf('bank'), 500000 - 120000 - 50000);
    expect(book.totalBalance, book.balanceOf('cash') + book.balanceOf('bank'));
  });

  test('a month counts only its own income and spending, transfers excluded', () {
    final dec = DateTime(2026, 12);
    expect(book.incomeIn(dec), 500000);
    expect(book.expenseIn(dec), 150000);
    expect(book.expenseByCategory(dec).keys.toList(), ['Rent', 'Food']);
  });

  test('monthly entries are added once on their day', () {
    final withRent = book.copyWith(recurring: const [
      RecurringMoney(id: 'r', kind: MoneyKind.expense, amountMinor: 1000, accountId: 'cash', category: 'Net', day: 10),
    ]);
    expect(withRent.applyRecurring(DateTime(2026, 12, 9)).entries.length, 5);
    final once = withRent.applyRecurring(DateTime(2026, 12, 10));
    expect(once.entries.length, 6);
    expect(once.applyRecurring(DateTime(2026, 12, 20)).entries.length, 6);
    expect(once.applyRecurring(DateTime(2027, 1, 10)).entries.length, 7);
  });

  test('debts track what is left and the book survives a round trip', () {
    final d = Debt(id: 'd', person: 'Rafi', amountMinor: 10000, lent: true, at: DateTime(2026, 12, 1)).withPaid(4000);
    expect(d.leftMinor, 6000);
    expect(d.withPaid(10000).settled, isTrue);
    final full = book.copyWith(
      debts: [d],
      goals: const [SavingsGoal(id: 'g', name: 'Trip', targetMinor: 50000, savedMinor: 1000)],
      budgets: const {'Food': 20000},
    );
    final back = PersonalBook.decode(full.encode());
    expect(back.entries.length, 5);
    expect(back.debts.single.paidMinor, 4000);
    expect(back.goals.single.savedMinor, 1000);
    expect(back.budgets['Food'], 20000);
    expect(back.balanceOf('cash'), full.balanceOf('cash'));
    expect(PersonalBook.decode('not json').entries, isEmpty);
  });
}
