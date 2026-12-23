import '../models/transaction.dart';

/// A line that can still come back from a sale.
class ReturnableLine {
  const ReturnableLine({required this.line, required this.returnedQuantity});

  final TransactionLine line;
  final double returnedQuantity;

  double get remaining => (line.quantity - returnedQuantity).clamp(0, line.quantity).toDouble();
}

/// What a return is worth and how it is settled: first against what the
/// customer still owes on the sale, then as cash handed back.
class ReturnPlan {
  const ReturnPlan({required this.lines, required this.valueMinor, required this.creditMinor, required this.refundMinor});

  final List<TransactionLine> lines;
  final int valueMinor;

  /// Taken off what the customer still owed on the sale.
  final int creditMinor;

  /// Given back in cash or by the chosen method.
  final int refundMinor;
}

/// Returns already recorded against [sale].
List<TransactionRecord> returnsOf(TransactionRecord sale, Iterable<TransactionRecord> all) => [
      for (final r in all)
        if (r.type == TransactionType.returnTransaction && r.reference == sale.id) r,
    ];

/// The sale's goods lines (discounts and other negative lines excluded) with
/// how much of each has already come back.
List<ReturnableLine> returnableLines(TransactionRecord sale, List<TransactionRecord> previous) {
  final returned = <String, double>{};
  for (final r in previous) {
    for (final l in r.lines) {
      if (l.sellingPriceMinor > 0) returned[l.description] = (returned[l.description] ?? 0) + l.quantity;
    }
  }
  final result = <ReturnableLine>[];
  for (final l in sale.lines) {
    if (l.sellingPriceMinor <= 0) continue;
    final already = returned[l.description] ?? 0;
    final used = already.clamp(0, l.quantity).toDouble();
    returned[l.description] = already - used;
    result.add(ReturnableLine(line: l, returnedQuantity: used));
  }
  return result;
}

/// Works out a return of [quantities] (sale line id → quantity) from [sale].
/// A whole-sale discount is shared out by value, so a returned item gives
/// back what was actually paid for it. Throws when a quantity is more than
/// can come back.
ReturnPlan planReturn(
  TransactionRecord sale,
  List<TransactionRecord> previous,
  Map<String, double> quantities, {
  required String discountLabel,
}) {
  final lines = returnableLines(sale, previous);
  final gross = sale.lines.where((l) => l.sellingPriceMinor > 0).fold<int>(0, (s, l) => s + l.lineTotalMinor);
  final discount = -sale.lines.where((l) => l.sellingPriceMinor < 0).fold<int>(0, (s, l) => s + l.lineTotalMinor);
  final out = <TransactionLine>[];
  var returnedGross = 0;
  for (final r in lines) {
    final q = quantities[r.line.id] ?? 0;
    if (q <= 0) continue;
    if (q > r.remaining + 1e-9) throw ArgumentError('More than can be returned for ${r.line.description}');
    final line = TransactionLine(
      id: 'ret-${r.line.id}',
      description: r.line.description,
      quantity: q,
      sellingPriceMinor: r.line.sellingPriceMinor,
      actualCostMinor: r.line.actualCostMinor,
    );
    returnedGross += line.lineTotalMinor;
    out.add(line);
  }
  if (out.isEmpty) throw ArgumentError('Nothing to return');
  if (discount > 0 && gross > 0) {
    final share = (discount * returnedGross / gross).round();
    if (share > 0) {
      out.add(TransactionLine(id: 'ret-discount', description: discountLabel, quantity: 1, sellingPriceMinor: -share, actualCostMinor: 0));
    }
  }
  final value = out.fold<int>(0, (s, l) => s + l.lineTotalMinor);
  final previousCredit = previous.fold<int>(0, (s, r) => s + (r.totalMinor - r.paidMinor));
  final stillOwed = (sale.dueMinor - previousCredit).clamp(0, sale.dueMinor);
  final credit = value < stillOwed ? value : stillOwed;
  return ReturnPlan(lines: out, valueMinor: value, creditMinor: credit, refundMinor: value - credit);
}

/// The return as a record: its total is the value returned and its paid
/// amount is the cash handed back, so the difference is what came off dues.
TransactionRecord returnRecord(
  TransactionRecord sale,
  ReturnPlan plan, {
  required String id,
  required DateTime at,
  PaymentMethod? method,
  String? reason,
}) =>
    TransactionRecord(
      id: id,
      type: TransactionType.returnTransaction,
      createdAt: at,
      lines: plan.lines,
      customerId: sale.customerId,
      reference: sale.id,
      note: reason,
      paymentMethod: plan.refundMinor > 0 ? (method ?? sale.paymentMethod ?? PaymentMethod.cash) : null,
      paidMinor: plan.refundMinor,
      paymentStatus: plan.refundMinor > 0 ? PaymentStatus.refunded : PaymentStatus.paid,
    );
