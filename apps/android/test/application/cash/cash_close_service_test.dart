import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/application/cash/cash_close_service.dart';
import 'package:songjog/data/cash/cash_close_repository.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/local/sqlite_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/cash_close.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

TransactionRecord _record(
  String id,
  TransactionType type,
  int paid,
  DateTime at, {
  PaymentMethod? method = PaymentMethod.cash,
}) =>
    TransactionRecord(
      id: id,
      type: type,
      createdAt: at,
      lines: [TransactionLine(id: '$id-l', description: id, quantity: 1, sellingPriceMinor: paid)],
      paymentMethod: method,
      paidMinor: paid,
      paymentStatus: PaymentStatus.paid,
    );

void main() {
  final day = DateTime(2026, 12, 23);

  test('counts only cash that moved through the drawer that day', () {
    final records = [
      _record('s1', TransactionType.sale, 50000, day.add(const Duration(hours: 10))),
      _record('s2', TransactionType.sale, 20000, day.add(const Duration(hours: 11)), method: PaymentMethod.mobileFinancialService),
      _record('s3', TransactionType.serviceSale, 10000, day.add(const Duration(hours: 12)), method: null),
      _record('e1', TransactionType.expense, 15000, day.add(const Duration(hours: 13))),
      _record('d1', TransactionType.deposit, 99900, day.add(const Duration(hours: 14))),
      _record('y1', TransactionType.sale, 70000, day.subtract(const Duration(hours: 2))),
    ];
    final moves = cashMovements(records, day);
    expect(moves.cashIn, 60000);
    expect(moves.cashOut, 15000);
  });

  group('service', () {
    late BusinessRepository business;
    late CashCloseService service;

    setUp(() {
      business = DefaultBusinessRepository(InMemoryStore());
      service = CashCloseService(closes: InMemoryCashCloseRepository(), business: business);
    });

    test('works out the gap, carries the count forward and keeps every recount', () async {
      await business.saveTransaction(_record('s1', TransactionType.sale, 50000, day.add(const Duration(hours: 10))));
      await business.saveTransaction(_record('e1', TransactionType.expense, 15000, day.add(const Duration(hours: 13))));

      final first = await service.dayFor(day);
      expect(first.suggestedOpeningMinor, 0);
      expect(first.lastClose, isNull);

      final short = await service.close(
        day: day,
        openingMinor: 100000,
        countedMinor: 130000,
        now: day.add(const Duration(hours: 21)),
      );
      expect(short.expectedMinor, 135000);
      expect(short.differenceMinor, -5000);

      final recount = await service.close(
        day: day,
        openingMinor: 100000,
        countedMinor: 135000,
        note: ' খুচরা পাওয়া গেছে ',
        now: day.add(const Duration(hours: 22)),
      );
      expect(recount.differenceMinor, 0);
      expect(recount.note, 'খুচরা পাওয়া গেছে');

      final again = await service.dayFor(day);
      expect(again.lastClose?.id, recount.id);
      expect(again.suggestedOpeningMinor, 100000);

      final next = await service.dayFor(day.add(const Duration(days: 1)));
      expect(next.suggestedOpeningMinor, 135000);
      expect(next.cashInMinor, 0);

      final history = await service.history();
      expect(history.map((c) => c.id), [recount.id]);
    });

    test('refuses negative amounts', () async {
      expect(
        () => service.close(day: day, openingMinor: -1, countedMinor: 0),
        throwsArgumentError,
      );
    });
  });

  test('sqlite keeps every count and returns the newest first', () async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('songjog_cash_');
    final store = await SqliteStore.open(databasePath: '${dir.path}/songjog.db', factory: databaseFactoryFfiNoIsolate);
    addTearDown(() async {
      await store.close();
      await dir.delete(recursive: true);
    });
    final repo = SqliteCashCloseRepository(store.database);
    CashClose close(String id, DateTime d, DateTime at, int counted) => CashClose(
          id: id,
          day: d,
          openingMinor: 1000,
          cashInMinor: 500,
          cashOutMinor: 200,
          countedMinor: counted,
          closedAt: at,
          note: id == 'b' ? 'নোট' : null,
        );
    await repo.add(close('a', day, day.add(const Duration(hours: 20)), 1300));
    await repo.add(close('b', day, day.add(const Duration(hours: 21)), 1250));
    await repo.add(close('c', day.subtract(const Duration(days: 1)), day, 900));
    final all = await repo.all();
    expect(all.map((c) => c.id), ['b', 'a', 'c']);
    expect(all.first.differenceMinor, -50);
    expect(all.first.note, 'নোট');
    expect(all.first.day, day);
  });
}
