import '../models/transaction.dart';

/// Current local summary, using the existing transaction model. Date bounds
/// are inclusive instants. This does not establish exact fractional-quantity
/// arithmetic, a general ledger or cash-flow accounting.
Map<String, dynamic> summarizeTransactions(
  Iterable<TransactionRecord> transactions, {
  DateTime? from,
  DateTime? to,
}) {
  var sales = 0;
  var expenses = 0;
  var receivables = 0;
  var purchases = 0;
  var payables = 0;
  var grossProfit = 0;
  var completeCosts = true;
  for (final transaction in transactions) {
    if (from != null && transaction.createdAt.isBefore(from)) continue;
    if (to != null && transaction.createdAt.isAfter(to)) continue;
    final isSale = transaction.type == TransactionType.sale ||
        transaction.type == TransactionType.serviceSale;
    if (isSale) {
      sales += transaction.totalMinor;
      if (transaction.paymentStatus == PaymentStatus.unpaid ||
          transaction.paymentStatus == PaymentStatus.partial) {
        receivables += transaction.dueMinor;
      }
      for (final line in transaction.lines) {
        final profit = line.grossProfitMinor;
        if (profit == null) {
          completeCosts = false;
        } else {
          grossProfit += profit;
        }
      }
    } else if (transaction.type == TransactionType.returnTransaction) {
      // Goods back from a customer undo part of a sale: the sale value, its
      // profit, and any part that was still owed.
      sales -= transaction.totalMinor;
      receivables -= transaction.totalMinor - transaction.paidMinor;
      for (final line in transaction.lines) {
        final profit = line.grossProfitMinor;
        if (profit == null) {
          completeCosts = false;
        } else {
          grossProfit -= profit;
        }
      }
    } else if (transaction.type == TransactionType.paymentReceived) {
      // A customer paying off an earlier sale settles part of what is owed;
      // the sale itself was already counted.
      receivables -= transaction.paidMinor;
    } else if (transaction.type == TransactionType.expense) {
      expenses += transaction.totalMinor;
    } else if (transaction.type == TransactionType.purchase) {
      purchases += transaction.totalMinor;
      // Unpaid stock purchases are money this business owes its suppliers.
      // Kept separate from receivables so the two are never netted.
      if (transaction.paymentStatus == PaymentStatus.unpaid ||
          transaction.paymentStatus == PaymentStatus.partial) {
        payables += transaction.dueMinor;
      }
    }
  }
  return {
    'sales': sales,
    'expenses': expenses,
    'grossProfit': completeCosts ? grossProfit : null,
    'outstandingDues': receivables < 0 ? 0 : receivables,
    'purchases': purchases,
    'payables': payables,
  };
}
