import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../domain/models/org_records.dart';

/// Nonprofit and association records (schema v14), one table, the kind's
/// own fields as JSON. Money records are never deleted.
abstract interface class OrgRepository {
  Future<void> save(OrgRecord record);
  Future<List<OrgRecord>> all({OrgKind? kind, bool includeArchived = false});
  Future<OrgRecord?> byId(String id);
}

class InMemoryOrgRepository implements OrgRepository {
  final Map<String, OrgRecord> _records = {};

  @override
  Future<void> save(OrgRecord record) async => _records[record.id] = record;

  @override
  Future<List<OrgRecord>> all({OrgKind? kind, bool includeArchived = false}) async => [
        for (final r in _records.values)
          if ((kind == null || r.kind == kind) && (includeArchived || !r.archived)) r,
      ]..sort((a, b) => b.at.compareTo(a.at));

  @override
  Future<OrgRecord?> byId(String id) async => _records[id];
}

class SqliteOrgRepository implements OrgRepository {
  SqliteOrgRepository(this._db);

  final Database _db;

  static Future<void> createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS org_record (
        id TEXT PRIMARY KEY,
        kind TEXT NOT NULL,
        at TEXT NOT NULL,
        archived INTEGER NOT NULL DEFAULT 0,
        data TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_org_record_kind ON org_record(kind, at)');
  }

  @override
  Future<void> save(OrgRecord record) async {
    await _db.insert(
      'org_record',
      {
        'id': record.id,
        'kind': record.kind.name,
        'at': record.at.toIso8601String(),
        'archived': record.archived ? 1 : 0,
        'data': jsonEncode(record.data),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  OrgRecord? _read(Map<String, Object?> row) {
    final kind = OrgKind.values.where((k) => k.name == row['kind']).firstOrNull;
    if (kind == null) return null;
    Object? data;
    try {
      data = jsonDecode(row['data']! as String);
    } on FormatException {
      data = null;
    }
    return OrgRecord(
      id: row['id']! as String,
      kind: kind,
      at: DateTime.parse(row['at']! as String),
      archived: row['archived'] == 1,
      data: data is Map ? data.cast<String, Object?>() : const {},
    );
  }

  @override
  Future<List<OrgRecord>> all({OrgKind? kind, bool includeArchived = false}) async {
    final where = <String>[
      if (kind != null) 'kind = ?',
      if (!includeArchived) 'archived = 0',
    ];
    final rows = await _db.query(
      'org_record',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: [if (kind != null) kind.name],
      orderBy: 'at DESC',
    );
    return [for (final r in rows) ?_read(r)];
  }

  @override
  Future<OrgRecord?> byId(String id) async {
    final rows = await _db.query('org_record', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _read(rows.single);
  }
}
