import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/local/sqlite_store.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

TransactionRecord record(String id, TransactionType type, DateTime date, {
  int? cost, PaymentStatus status = PaymentStatus.paid, int paid = 0,
}) => TransactionRecord(
  id: id, type: type, createdAt: date, paymentStatus: status, paidMinor: paid,
  lines: [
    TransactionLine(id: '$id-1', description: 'first', quantity: 1, sellingPriceMinor: 1000, actualCostMinor: cost),
    TransactionLine(id: '$id-2', description: 'second', quantity: 1, sellingPriceMinor: 500, actualCostMinor: cost),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('SQLite and memory agree on expense, receivables, boundaries and missing costs', () async {
    final dir = await Directory.systemTemp.createTemp('songjog_summary_');
    final sqlite = await SqliteStore.open(databasePath: '${dir.path}/test.db', factory: databaseFactoryFfiNoIsolate);
    final memory = InMemoryStore();
    final day = DateTime(2026, 12, 11);
    try {
      for (final store in <LocalStore>[memory, sqlite]) {
        await store.saveTransaction(record('previous', TransactionType.sale, day.subtract(const Duration(seconds: 1)), cost: 100));
        await store.saveTransaction(record('sale', TransactionType.sale, day, status: PaymentStatus.partial, paid: 500));
        await store.saveTransaction(record('expense', TransactionType.expense, day, paid: 1500));
        await store.saveTransaction(record('purchase', TransactionType.purchase, day, status: PaymentStatus.unpaid));
        final summary = await store.getFinancialSummary(from: day, to: day);
        expect(summary['sales'], 1500);
        expect(summary['expenses'], 1500);
        expect(summary['grossProfit'], isNull);
        expect(summary['outstandingDues'], 1000);
      }
      expect(await sqlite.getFinancialSummary(from: day, to: day), await memory.getFinancialSummary(from: day, to: day));
    } finally {
      await sqlite.close();
      await dir.delete(recursive: true);
    }
  });
}
