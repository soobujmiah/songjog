import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../domain/models/change_entry.dart';

/// Append-only record of every change to records (schema v12 table
/// core_change_log). Entries are never updated or deleted.
abstract interface class ChangeLog {
  Future<void> add(ChangeEntry entry);

  /// Newest first. With [entity] and [entityId], only that record.
  Future<List<ChangeEntry>> entries({String? entity, String? entityId, int limit = 500});
}

class InMemoryChangeLog implements ChangeLog {
  final List<ChangeEntry> _entries = [];

  @override
  Future<void> add(ChangeEntry entry) async => _entries.add(entry);

  @override
  Future<List<ChangeEntry>> entries({String? entity, String? entityId, int limit = 500}) async {
    final list = [
      for (final e in _entries)
        if ((entity == null || e.entity == entity) && (entityId == null || e.entityId == entityId)) e,
    ]..sort((a, b) => b.at.compareTo(a.at));
    return list.take(limit).toList();
  }
}

class SqliteChangeLog implements ChangeLog {
  SqliteChangeLog(this._db);

  final Database _db;

  @override
  Future<void> add(ChangeEntry entry) async {
    await _db.insert('core_change_log', {
      'id': entry.id,
      'at': entry.at.toIso8601String(),
      'entity': entry.entity,
      'entity_id': entry.entityId,
      'action': entry.action.name,
      'label': entry.label,
      'before_json': jsonEncode(entry.before),
      'after_json': jsonEncode(entry.after),
    });
  }

  @override
  Future<List<ChangeEntry>> entries({String? entity, String? entityId, int limit = 500}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (entity != null) {
      where.add('entity = ?');
      args.add(entity);
    }
    if (entityId != null) {
      where.add('entity_id = ?');
      args.add(entityId);
    }
    final rows = await _db.query(
      'core_change_log',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'at DESC',
      limit: limit,
    );
    Map<String, String> fields(Object? raw) {
      if (raw is! String) return const {};
      try {
        final decoded = jsonDecode(raw);
        return decoded is Map ? {for (final e in decoded.entries) '${e.key}': '${e.value}'} : const {};
      } on FormatException {
        return const {};
      }
    }

    return [
      for (final r in rows)
        ChangeEntry(
          id: r['id']! as String,
          at: DateTime.parse(r['at']! as String),
          entity: r['entity']! as String,
          entityId: r['entity_id']! as String,
          action: ChangeAction.values.firstWhere((a) => a.name == r['action'], orElse: () => ChangeAction.edited),
          label: r['label'] as String?,
          before: fields(r['before_json']),
          after: fields(r['after_json']),
        ),
    ];
  }
}

/// Records changes; skips an edit that changed nothing.
class ChangeRecorder {
  ChangeRecorder(this.log, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final ChangeLog log;
  final DateTime Function() _clock;
  int _sequence = 0;

  String _id() => 'chg-${_clock().microsecondsSinceEpoch}-${_sequence++}';

  Future<void> added(String entity, String id, {String? label, Map<String, String> fields = const {}}) =>
      log.add(ChangeEntry(id: _id(), at: _clock(), entity: entity, entityId: id, action: ChangeAction.added, label: label, after: fields));

  Future<void> edited(
    String entity,
    String id, {
    String? label,
    required Map<String, String> before,
    required Map<String, String> after,
  }) async {
    final entry = ChangeEntry(
      id: _id(),
      at: _clock(),
      entity: entity,
      entityId: id,
      action: ChangeAction.edited,
      label: label,
      before: before,
      after: after,
    );
    if (entry.changes.isEmpty) return;
    await log.add(entry);
  }

  Future<void> action(String entity, String id, ChangeAction action, {String? label, Map<String, String> fields = const {}}) =>
      log.add(ChangeEntry(id: _id(), at: _clock(), entity: entity, entityId: id, action: action, label: label, before: fields));
}
