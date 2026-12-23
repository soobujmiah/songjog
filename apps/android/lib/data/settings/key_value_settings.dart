import 'package:sqflite/sqflite.dart';

/// Small named settings kept with the business data, so they travel in the
/// full backup and come back on restore (schema v12).
abstract interface class KeyValueSettings {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class InMemoryKeyValueSettings implements KeyValueSettings {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;
}

class SqliteKeyValueSettings implements KeyValueSettings {
  SqliteKeyValueSettings(this._db);

  final Database _db;

  /// Settings and change-log tables (schema v12). Additive only. The change
  /// log is append-only: rows are never updated or deleted.
  static Future<void> createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS core_setting (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS core_change_log (
        id TEXT PRIMARY KEY,
        at TEXT NOT NULL,
        entity TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        action TEXT NOT NULL,
        label TEXT,
        before_json TEXT,
        after_json TEXT
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_change_log_entity ON core_change_log(entity, entity_id)');
  }

  @override
  Future<String?> read(String key) async {
    final rows = await _db.query('core_setting', where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.single['value'] as String?;
  }

  @override
  Future<void> write(String key, String value) async {
    await _db.insert('core_setting', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
