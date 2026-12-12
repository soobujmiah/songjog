import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/data/local/sqlite_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('failed upgrade rolls back and retry preserves an existing database', () async {
    final directory = await Directory.systemTemp.createTemp('songjog_upgrade_');
    final path = '${directory.path}/business.db';
    final factory = databaseFactoryFfiNoIsolate;
    try {
      // A deliberately inconsistent v1 database triggers a failure after
      // the v2 migration has already changed the schema. This tests rollback,
      // not a supported automatic repair strategy.
      final original = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute('CREATE TABLE business_profile (id TEXT PRIMARY KEY, name TEXT NOT NULL, workspace_kind TEXT NOT NULL, business_type TEXT NOT NULL, subtype TEXT, phone TEXT, address TEXT)');
            await db.execute('CREATE TABLE transactions (id TEXT PRIMARY KEY, customer_id TEXT)');
            await db.execute('CREATE TABLE customers (id TEXT PRIMARY KEY)');
            await db.insert('business_profile', {
              'id': 'original',
              'name': 'Existing business',
              'workspace_kind': 'business',
              'business_type': 'retail',
            });
            await db.insert('transactions', {'id': 'existing-sale'});
          },
        ),
      );
      await original.close();

      for (var attempt = 0; attempt < 2; attempt++) {
        await expectLater(
          AppServices.create(
            openStore: () => SqliteStore.open(databasePath: path, factory: factory),
          ),
          throwsA(isA<StorageUnavailableException>()),
        );
      }

      final inspection = await factory.openDatabase(path);
      try {
        expect(await inspection.getVersion(), 1);
        expect((await inspection.query('business_profile')).single['name'], 'Existing business');
        expect((await inspection.query('transactions')).single['id'], 'existing-sale');
        final columns = await inspection.rawQuery('PRAGMA table_info(transactions)');
        expect(columns.map((row) => row['name']), isNot(contains('currency_code')));
        final indexes = await inspection.rawQuery('PRAGMA index_list(transactions)');
        expect(indexes.map((row) => row['name']), isNot(contains('idx_transactions_customer_id')));
        // Only the test removes its deliberately conflicting table, allowing a
        // subsequent open to demonstrate the original records remain readable.
        await inspection.execute('DROP TABLE customers');
      } finally {
        await inspection.close();
      }

      final reopened = await SqliteStore.open(databasePath: path, factory: factory);
      try {
        expect((await reopened.loadBusinessProfile())?.name, 'Existing business');
      } finally {
        await reopened.close();
      }
      final verification = await factory.openDatabase(path);
      try {
        expect(await verification.getVersion(), SqliteStore.databaseVersion);
        expect((await verification.query('transactions')).single['id'], 'existing-sale');
      } finally {
        await verification.close();
      }
    } finally {
      await directory.delete(recursive: true);
    }
  });
}
