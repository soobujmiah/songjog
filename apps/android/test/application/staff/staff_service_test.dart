import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/application/staff/staff_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/data/staff/staff_repository.dart';
import 'package:songjog/domain/models/staff.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:songjog/domain/services/accounts_report.dart';

void main() {
  late StaffService service;
  late BusinessRepository business;
  late InMemoryStaffRepository staff;
  final member = StaffMember(id: 's1', name: 'করিম', joinedOn: DateTime(2026, 1, 1), monthlySalaryMinor: 1200000);

  setUp(() async {
    business = DefaultBusinessRepository(InMemoryStore());
    staff = InMemoryStaffRepository();
    await staff.saveStaff(member);
    service = StaffService(staff: staff, business: business);
  });

  test('pay is a salary expense, so the accounts report counts it once', () async {
    final record = await service.pay(
      member: member,
      month: DateTime(2026, 11),
      kind: StaffPaymentKind.salary,
      amountMinor: 1000000,
      method: PaymentMethod.cash,
      at: DateTime(2026, 11, 30, 18),
    );
    expect(record.type, TransactionType.expense);
    expect(record.category, ExpenseHeads.salary);
    expect(record.reference, 'staff:s1:2026-11:salary');

    final entries = entriesFromTransactions(await business.getTransactions());
    final report = buildAccountsReport(entries, periodContaining(ReportPeriod.month, DateTime(2026, 11)));
    expect(report.expensesMinor, 1000000);
    expect(report.expensesByHead, {ExpenseHeads.salary: 1000000});
  });

  test('a month shows salary, advances, bonus, what is owed and attendance', () async {
    final november = DateTime(2026, 11);
    await service.pay(member: member, month: november, kind: StaffPaymentKind.advance, amountMinor: 200000, at: DateTime(2026, 11, 10));
    await service.pay(member: member, month: november, kind: StaffPaymentKind.salary, amountMinor: 700000, at: DateTime(2026, 11, 30));
    await service.pay(member: member, month: november, kind: StaffPaymentKind.bonus, amountMinor: 50000, at: DateTime(2026, 11, 30, 1));
    await service.pay(member: member, month: DateTime(2026, 10), kind: StaffPaymentKind.salary, amountMinor: 1200000, at: DateTime(2026, 10, 31));
    await staff.markAttendance(StaffAttendance(staffId: 's1', day: DateTime(2026, 11, 2), status: StaffAttendanceStatus.present));
    await staff.markAttendance(StaffAttendance(staffId: 's1', day: DateTime(2026, 11, 3), status: StaffAttendanceStatus.absent));
    await staff.markAttendance(StaffAttendance(staffId: 's1', day: DateTime(2026, 12, 1), status: StaffAttendanceStatus.present));

    final month = await service.month(member, DateTime(2026, 11, 15));
    expect(month.paidSalaryMinor, 700000);
    expect(month.advanceMinor, 200000);
    expect(month.bonusMinor, 50000);
    expect(month.remainingMinor, 300000);
    expect(month.attendance, {StaffAttendanceStatus.present: 1, StaffAttendanceStatus.absent: 1});

    final payments = await service.payments('s1');
    expect(payments.length, 4);
    expect(payments.first.paidAt, DateTime(2026, 11, 30, 1));
  });

  test('what is owed never goes below zero, and zero or negative pay is refused', () async {
    await service.pay(member: member, month: DateTime(2026, 11), kind: StaffPaymentKind.salary, amountMinor: 1500000);
    expect((await service.month(member, DateTime(2026, 11))).remainingMinor, 0);
    expect(
      () => service.pay(member: member, month: DateTime(2026, 11), kind: StaffPaymentKind.salary, amountMinor: 0),
      throwsArgumentError,
    );
  });
}
