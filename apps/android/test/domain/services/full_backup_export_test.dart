import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/data/local/sqlite_store.dart';
import 'package:songjog/data/staff/staff_repository.dart';
import 'package:songjog/domain/models/product.dart';
import 'package:songjog/domain/models/staff.dart';
import 'package:songjog/domain/services/user_data_export.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late SqliteStore store;
  late Directory dir;

  setUp(() async {
    sqfliteFfiInit();
    dir = await Directory.systemTemp.createTemp('songjog_backup_');
    store = await SqliteStore.open(databasePath: '${dir.path}/songjog.db', factory: databaseFactoryFfiNoIsolate);
  });

  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  test('an undated export from the device database carries every table', () async {
    await store.saveProduct(const Product(id: 'p1', name: 'চাল', sellingPriceMinor: 7000, barcode: '222'));
    await SqliteStaffRepository(store.database)
        .saveStaff(StaffMember(id: 's1', name: 'করিম', joinedOn: DateTime(2026, 1, 5)));

    final json = jsonDecode(await UserDataExport.toJson(store: store)) as Map<String, Object?>;
    final manifest = json['manifest']! as Map<String, Object?>;
    expect(manifest['sections'], contains('all_tables'));
    final all = json['all_tables']! as Map<String, Object?>;
    expect(all['database_schema_version'], SqliteStore.databaseVersion);
    final tables = all['tables']! as Map<String, Object?>;
    expect(tables.keys, containsAll(['products', 'transactions', 'core_staff', 'core_cash_close']));
    expect(tables.keys, isNot(contains('android_metadata')));
    final products = tables['products']! as List;
    expect((products.single as Map)['barcode'], '222');
    expect(((tables['core_staff']! as List).single as Map)['name'], 'করিম');
  });

  test('a dated export is a report and leaves the full backup out', () async {
    final json = jsonDecode(await UserDataExport.toJson(store: store, start: DateTime(2026, 1, 1)))
        as Map<String, Object?>;
    expect(json.containsKey('all_tables'), isFalse);
  });
}
