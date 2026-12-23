import 'transaction.dart';

/// One count of the cash drawer at the end of a day. Records are never
/// edited: a recount adds a new record and the newest one for a day counts.
class CashClose {
  const CashClose({
    required this.id,
    required this.day,
    required this.openingMinor,
    required this.cashInMinor,
    required this.cashOutMinor,
    required this.countedMinor,
    required this.closedAt,
    this.note,
  });

  final String id;

  /// The day counted (time of day ignored).
  final DateTime day;

  /// Cash in the drawer when the day started.
  final int openingMinor;

  /// Cash taken and paid out that day, as recorded when the count was saved.
  final int cashInMinor;
  final int cashOutMinor;

  /// What was actually in the drawer.
  final int countedMinor;
  final DateTime closedAt;
  final String? note;

  int get expectedMinor => openingMinor + cashInMinor - cashOutMinor;

  /// Positive: more cash than expected; negative: short.
  int get differenceMinor => countedMinor - expectedMinor;
}

/// Types whose paid amount comes into the drawer, and types whose paid
/// amount leaves it. Transfers, bank deposits and adjustments do not touch
/// the drawer here.
const cashInTypes = {TransactionType.sale, TransactionType.serviceSale, TransactionType.paymentReceived};
const cashOutTypes = {
  TransactionType.expense,
  TransactionType.purchase,
  TransactionType.paymentMade,
  TransactionType.refund,
  TransactionType.returnTransaction,
  TransactionType.withdrawal,
};

/// A record paid in cash. Records saved without a method are older counter
/// sales and expenses, which were cash.
bool paidInCash(TransactionRecord record) =>
    record.paymentMethod == null || record.paymentMethod == PaymentMethod.cash;

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// Cash in and out of the drawer on [day].
({int cashIn, int cashOut}) cashMovements(Iterable<TransactionRecord> records, DateTime day) {
  var cashIn = 0;
  var cashOut = 0;
  for (final record in records) {
    if (!sameDay(record.createdAt, day) || !paidInCash(record)) continue;
    if (cashInTypes.contains(record.type)) cashIn += record.paidMinor;
    if (cashOutTypes.contains(record.type)) cashOut += record.paidMinor;
  }
  return (cashIn: cashIn, cashOut: cashOut);
}
