import 'dart:convert';

import 'package:sqflite/sqflite.dart';

/// Why a file cannot be restored.
enum BackupProblem {
  /// Not a Songjog backup, or not readable.
  notABackup,

  /// A report export (dated, or from an old app) without the full tables.
  noTables,

  /// Made by a newer app; this app must be updated first.
  newerApp,
}

class BackupException implements Exception {
  const BackupException(this.problem);

  final BackupProblem problem;

  @override
  String toString() => 'BackupException(${problem.name})';
}

/// A backup read from a file, checked and ready to restore.
class BackupContents {
  const BackupContents({required this.createdAt, required this.schemaVersion, required this.tables});

  final DateTime? createdAt;
  final int schemaVersion;
  final Map<String, List<Map<String, Object?>>> tables;

  int rowsIn(String table) => tables[table]?.length ?? 0;
}

/// Reads and checks a backup made by "Back up all my data".
BackupContents readBackup(String text, {required int currentSchemaVersion}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    throw const BackupException(BackupProblem.notABackup);
  }
  if (decoded is! Map) throw const BackupException(BackupProblem.notABackup);
  final manifest = decoded['manifest'];
  if (manifest is! Map || manifest['kind'] != 'user_data') {
    throw const BackupException(BackupProblem.notABackup);
  }
  final all = decoded['all_tables'];
  if (all is! Map || all['tables'] is! Map) throw const BackupException(BackupProblem.noTables);
  final version = all['database_schema_version'];
  if (version is! int) throw const BackupException(BackupProblem.notABackup);
  if (version > currentSchemaVersion) throw const BackupException(BackupProblem.newerApp);
  final tables = <String, List<Map<String, Object?>>>{};
  for (final entry in (all['tables'] as Map).entries) {
    final rows = entry.value;
    if (entry.key is! String || rows is! List) throw const BackupException(BackupProblem.notABackup);
    tables[entry.key as String] = [
      for (final row in rows)
        if (row is Map) Map<String, Object?>.from(row) else throw const BackupException(BackupProblem.notABackup),
    ];
  }
  return BackupContents(
    createdAt: DateTime.tryParse('${manifest['created_at'] ?? manifest['createdAt'] ?? ''}'),
    schemaVersion: version,
    tables: tables,
  );
}

/// Replaces every user table with the backup's rows, all in one transaction:
/// either the whole backup is in place or nothing changed. Columns this app
/// no longer has are skipped; tables missing from an older backup end empty.
Future<void> restoreBackup(Database db, BackupContents backup) async {
  await db.transaction((txn) async {
    final names = [
      for (final row in await txn.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%' AND name != 'android_metadata'",
      ))
        row['name']! as String,
    ];
    for (final name in names) {
      await txn.delete(name);
    }
    for (final name in names) {
      final rows = backup.tables[name];
      if (rows == null || rows.isEmpty) continue;
      final columns = {
        for (final info in await txn.rawQuery('PRAGMA table_info("$name")')) info['name']! as String,
      };
      for (final row in rows) {
        await txn.insert(name, {
          for (final entry in row.entries)
            if (columns.contains(entry.key)) entry.key: entry.value,
        });
      }
    }
  });
}
