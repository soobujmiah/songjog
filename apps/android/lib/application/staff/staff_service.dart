import '../../data/repositories/business_repository.dart';
import '../../data/staff/staff_repository.dart';
import '../../domain/models/staff.dart';
import '../../domain/models/transaction.dart';
import '../../domain/services/accounts_report.dart';

/// One staff payment, read back from the expense that recorded it.
class StaffPayment {
  const StaffPayment({
    required this.transactionId,
    required this.month,
    required this.kind,
    required this.amountMinor,
    required this.paidAt,
    this.method,
  });

  final String transactionId;
  final DateTime month;
  final StaffPaymentKind kind;
  final int amountMinor;
  final DateTime paidAt;
  final PaymentMethod? method;
}

/// A staff member's month: attendance counts and what was paid against the
/// agreed salary. Advances are taken off what is still owed.
class StaffMonth {
  const StaffMonth({
    required this.month,
    required this.salaryMinor,
    required this.paidSalaryMinor,
    required this.advanceMinor,
    required this.bonusMinor,
    required this.attendance,
  });

  final DateTime month;
  final int salaryMinor;
  final int paidSalaryMinor;
  final int advanceMinor;
  final int bonusMinor;
  final Map<StaffAttendanceStatus, int> attendance;

  /// Still owed for the month; never below zero.
  int get remainingMinor {
    final left = salaryMinor - paidSalaryMinor - advanceMinor;
    return left < 0 ? 0 : left;
  }
}

/// Staff records and pay. Every payment is an expense under the salary head
/// in the shared ledger, so the accounts report counts it exactly once.
class StaffService {
  const StaffService({required this.staff, required this.business});

  final StaffRepository staff;
  final BusinessRepository business;

  Future<TransactionRecord> pay({
    required StaffMember member,
    required DateTime month,
    required StaffPaymentKind kind,
    required int amountMinor,
    PaymentMethod? method,
    DateTime? at,
  }) async {
    if (amountMinor <= 0) throw ArgumentError.value(amountMinor, 'amountMinor', 'must be positive');
    final now = at ?? DateTime.now();
    final record = TransactionRecord(
      id: 'staffpay-${now.microsecondsSinceEpoch}',
      type: TransactionType.expense,
      createdAt: now,
      category: ExpenseHeads.salary,
      reference: staffPaymentReference(member.id, month, kind),
      paymentStatus: PaymentStatus.paid,
      paymentMethod: method,
      paidMinor: amountMinor,
      lines: [
        TransactionLine(
          id: 'staffpay-${now.microsecondsSinceEpoch}-1',
          description: member.name,
          quantity: 1,
          sellingPriceMinor: amountMinor,
        ),
      ],
    );
    await business.saveTransaction(record);
    return record;
  }

  Future<List<StaffPayment>> payments(String staffId) async {
    final all = await business.getTransactions();
    final result = <StaffPayment>[];
    for (final record in all) {
      if (record.type != TransactionType.expense) continue;
      final ref = parseStaffPaymentReference(record.reference);
      if (ref == null || ref.staffId != staffId) continue;
      result.add(StaffPayment(
        transactionId: record.id,
        month: ref.month,
        kind: ref.kind,
        amountMinor: record.totalMinor,
        paidAt: record.createdAt,
        method: record.paymentMethod,
      ));
    }
    result.sort((a, b) => b.paidAt.compareTo(a.paidAt));
    return result;
  }

  Future<StaffMonth> month(StaffMember member, DateTime month) async {
    final start = DateTime(month.year, month.month);
    final end = DateTime(month.year, month.month + 1);
    final paid = (await payments(member.id)).where((p) => p.month == start);
    int sum(StaffPaymentKind kind) =>
        paid.where((p) => p.kind == kind).fold(0, (total, p) => total + p.amountMinor);
    final marks = await staff.getAttendance(from: start, to: end, staffId: member.id);
    final counts = <StaffAttendanceStatus, int>{};
    for (final mark in marks) {
      counts[mark.status] = (counts[mark.status] ?? 0) + 1;
    }
    return StaffMonth(
      month: start,
      salaryMinor: member.monthlySalaryMinor,
      paidSalaryMinor: sum(StaffPaymentKind.salary),
      advanceMinor: sum(StaffPaymentKind.advance),
      bonusMinor: sum(StaffPaymentKind.bonus),
      attendance: counts,
    );
  }
}
