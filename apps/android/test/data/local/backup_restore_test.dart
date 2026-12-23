import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/data/cash/cash_close_repository.dart';
import 'package:songjog/data/local/backup_restore.dart';
import 'package:songjog/data/local/sqlite_store.dart';
import 'package:songjog/domain/models/cash_close.dart';
import 'package:songjog/domain/models/product.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:songjog/domain/services/user_data_export.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory dir;
  late SqliteStore store;

  Future<SqliteStore> open(String name) =>
      SqliteStore.open(databasePath: '${dir.path}/$name.db', factory: databaseFactoryFfiNoIsolate);

  setUp(() async {
    sqfliteFfiInit();
    dir = await Directory.systemTemp.createTemp('songjog_restore_');
    store = await open('phone');
  });

  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  Future<void> fill(SqliteStore target) async {
    await target.saveProduct(const Product(id: 'p1', name: 'চাল', sellingPriceMinor: 7000, barcode: '222'));
    await target.saveTransaction(TransactionRecord(
      id: 't1',
      type: TransactionType.sale,
      createdAt: DateTime(2026, 12, 20, 10),
      lines: const [TransactionLine(id: 'l1', description: 'চাল', quantity: 1.5, sellingPriceMinor: 7000)],
      paymentMethod: PaymentMethod.cash,
      paidMinor: 10500,
      paymentStatus: PaymentStatus.paid,
    ));
    await SqliteCashCloseRepository(target.database).add(CashClose(
      id: 'c1',
      day: DateTime(2026, 12, 20),
      openingMinor: 0,
      cashInMinor: 10500,
      cashOutMinor: 0,
      countedMinor: 10500,
      closedAt: DateTime(2026, 12, 20, 21),
    ));
  }

  test('a backup taken on one phone brings everything back on another', () async {
    await fill(store);
    final file = await UserDataExport.toJson(store: store);

    final other = await open('new-phone');
    addTearDown(other.close);
    await other.saveProduct(const Product(id: 'old', name: 'পুরনো', sellingPriceMinor: 100));

    final backup = readBackup(file, currentSchemaVersion: SqliteStore.databaseVersion);
    expect(backup.rowsIn('products'), 1);
    expect(backup.rowsIn('transactions'), 1);
    await restoreBackup(other.database, backup);

    final products = await other.getProducts();
    expect(products.map((p) => p.id), ['p1']);
    expect(products.single.barcode, '222');
    final sale = (await other.loadTransactions()).single;
    expect(sale.lines.single.quantity, 1.5);
    expect(sale.paidMinor, 10500);
    expect((await SqliteCashCloseRepository(other.database).all()).single.countedMinor, 10500);
  });

  test('a backup that breaks a rule leaves the phone unchanged', () async {
    await fill(store);
    final good = jsonDecode(await UserDataExport.toJson(store: store)) as Map<String, Object?>;
    final tables = (good['all_tables']! as Map)['tables'] as Map;
    // A product without a name is refused by the table, halfway through.
    (tables['products'] as List).add({'id': 'p2', 'name': null, 'selling_price_minor': 1});

    final other = await open('target');
    addTearDown(other.close);
    await other.saveProduct(const Product(id: 'keep', name: 'রাখুন', sellingPriceMinor: 100));
    final backup = readBackup(jsonEncode(good), currentSchemaVersion: SqliteStore.databaseVersion);
    await expectLater(restoreBackup(other.database, backup), throwsA(anything));
    expect((await other.getProducts()).map((p) => p.id), ['keep']);
    expect(await other.loadTransactions(), isEmpty);
  });

  test('columns this app does not have are skipped', () async {
    await fill(store);
    final json = jsonDecode(await UserDataExport.toJson(store: store)) as Map<String, Object?>;
    final products = ((json['all_tables']! as Map)['tables'] as Map)['products'] as List;
    (products.single as Map)['colour_from_a_future_app'] = 'red';
    final other = await open('skip');
    addTearDown(other.close);
    await restoreBackup(other.database, readBackup(jsonEncode(json), currentSchemaVersion: SqliteStore.databaseVersion));
    expect((await other.getProducts()).single.name, 'চাল');
  });

  test('files that are not full backups, or come from a newer app, are refused', () async {
    Matcher problem(BackupProblem p) =>
        throwsA(isA<BackupException>().having((e) => e.problem, 'problem', p));
    expect(() => readBackup('not json', currentSchemaVersion: 11), problem(BackupProblem.notABackup));
    expect(() => readBackup('{"manifest":{"kind":"diagnostic"}}', currentSchemaVersion: 11),
        problem(BackupProblem.notABackup));
    final report = await UserDataExport.toJson(store: store, start: DateTime(2026, 1, 1));
    expect(() => readBackup(report, currentSchemaVersion: 11), problem(BackupProblem.noTables));
    final full = await UserDataExport.toJson(store: store);
    expect(() => readBackup(full, currentSchemaVersion: SqliteStore.databaseVersion - 1),
        problem(BackupProblem.newerApp));
  });
}
