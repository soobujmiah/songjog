import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/local/sqlite_store.dart';

/// One organization kept on this phone, each in its own database file.
class WorkspaceEntry {
  const WorkspaceEntry({required this.id, required this.dbFile, this.name = '', this.type = ''});

  final String id;
  final String dbFile;
  final String name;

  /// The organization type's key, such as `school`.
  final String type;

  Map<String, Object?> toJson() => {'id': id, 'db_file': dbFile, 'name': name, 'type': type};

  static WorkspaceEntry? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String || raw['db_file'] is! String) return null;
    return WorkspaceEntry(
      id: raw['id'] as String,
      dbFile: raw['db_file'] as String,
      name: raw['name'] is String ? raw['name'] as String : '',
      type: raw['type'] is String ? raw['type'] as String : '',
    );
  }
}

/// Thrown when no organization is open, so the phone shows the list of
/// organizations instead of one workspace.
class NoActiveWorkspace implements Exception {
  const NoActiveWorkspace();
}

/// The organizations on this phone and which one is open. The first install
/// keeps the original database as the first organization, so nothing moves.
class WorkspaceDirectory {
  WorkspaceDirectory._(this.entries, this.activeId);

  static const storageKey = 'songjog_workspaces';

  final List<WorkspaceEntry> entries;
  String? activeId;

  WorkspaceEntry? get active => entries.where((e) => e.id == activeId).firstOrNull;

  static Future<WorkspaceDirectory> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw != null) {
      try {
        final m = jsonDecode(raw);
        if (m is Map) {
          final list = m['entries'];
          final entries = [if (list is List) for (final e in list) ?WorkspaceEntry.fromJson(e)];
          if (entries.isNotEmpty) {
            final active = m['active'] is String ? m['active'] as String : null;
            return WorkspaceDirectory._(entries, entries.any((e) => e.id == active) ? active : null);
          }
        }
      } on FormatException {
        // Fall through to the original layout.
      }
    }
    return WorkspaceDirectory._([const WorkspaceEntry(id: 'main', dbFile: SqliteStore.databaseName)], 'main');
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, jsonEncode({'active': activeId, 'entries': [for (final e in entries) e.toJson()]}));
  }

  /// A new, empty organization, opened next.
  WorkspaceEntry add({DateTime? now}) {
    final id = 'w${(now ?? DateTime.now()).microsecondsSinceEpoch}';
    final entry = WorkspaceEntry(id: id, dbFile: 'songjog_$id.db');
    entries.add(entry);
    activeId = id;
    return entry;
  }

  void describe(String id, {required String name, required String type}) {
    final i = entries.indexWhere((e) => e.id == id);
    if (i < 0) return;
    entries[i] = WorkspaceEntry(id: id, dbFile: entries[i].dbFile, name: name, type: type);
  }
}

/// Asks the app to close the open organization and start again from the
/// directory (another organization, or the list of organizations).
class AppRestart {
  AppRestart._();

  static final ValueNotifier<int> requests = ValueNotifier(0);

  static void request() => requests.value++;
}
