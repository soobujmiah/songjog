import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/data/local/sqlite_store.dart';
import 'package:songjog/data/settings/change_log.dart';
import 'package:songjog/data/settings/key_value_settings.dart';
import 'package:songjog/domain/models/change_entry.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('an edit that changes nothing is not logged; real changes list what moved', () async {
    final log = InMemoryChangeLog();
    var now = DateTime(2026, 12, 23, 10);
    final changes = ChangeRecorder(log, clock: () => now);
    await changes.added('person', 'p1', label: 'রিমা', fields: {'person_name': 'রিমা'});
    now = now.add(const Duration(minutes: 1));
    await changes.edited('person', 'p1', label: 'রিমা', before: {'person_name': 'রিমা'}, after: {'person_name': 'রিমা'});
    await changes.edited(
      'person',
      'p1',
      label: 'রিমা আক্তার',
      before: {'person_name': 'রিমা', 'phone': '017'},
      after: {'person_name': 'রিমা আক্তার'},
    );
    final entries = await log.entries(entity: 'person', entityId: 'p1');
    expect(entries.map((e) => e.action), [ChangeAction.edited, ChangeAction.added]);
    expect(entries.first.changes, [('person_name', 'রিমা', 'রিমা আক্তার'), ('phone', '017', null)]);
  });

  test('the database keeps the log and the settings across reopening', () async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('songjog_log_');
    addTearDown(() => dir.delete(recursive: true));
    Future<SqliteStore> open() =>
        SqliteStore.open(databasePath: '${dir.path}/s.db', factory: databaseFactoryFfiNoIsolate);

    var store = await open();
    await ChangeRecorder(SqliteChangeLog(store.database)).edited(
      'program',
      'g1',
      label: 'ষষ্ঠ শ্রেণি',
      before: {'program_course_fee': '1000'},
      after: {'program_course_fee': '1200'},
    );
    await SqliteKeyValueSettings(store.database).write('document_style', '{"template":"modern"}');
    await store.close();

    store = await open();
    addTearDown(store.close);
    final entries = await SqliteChangeLog(store.database).entries();
    expect(entries.single.label, 'ষষ্ঠ শ্রেণি');
    expect(entries.single.changes.single, ('program_course_fee', '1000', '1200'));
    expect(await SqliteKeyValueSettings(store.database).read('document_style'), '{"template":"modern"}');
  });
}
