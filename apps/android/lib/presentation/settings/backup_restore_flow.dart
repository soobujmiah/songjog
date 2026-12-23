import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../data/local/backup_restore.dart';
import '../../data/local/sqlite_store.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// Returns the chosen backup file's text, or null when the person cancels.
typedef BackupFilePicker = Future<String?> Function();

/// Seam for tests: a real file chooser cannot open in a widget test.
class BackupFiles {
  const BackupFiles._();

  static BackupFilePicker pick = _pickWithSystemChooser;

  static void resetForTests() => pick = _pickWithSystemChooser;

  static Future<String?> _pickWithSystemChooser() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    final file = result?.files.singleOrNull;
    if (file == null) return null;
    final bytes = file.bytes ?? (file.path == null ? null : await File(file.path!).readAsBytes());
    return bytes == null ? null : utf8.decode(bytes, allowMalformed: false);
  }
}

/// Picks a backup, shows what it holds, asks once, then replaces this
/// phone's records with it in one step.
Future<void> runBackupRestore(BuildContext context, AppServices services, AppLocale locale) async {
  String t(String key) => AppText.get(locale, key);
  final messenger = ScaffoldMessenger.of(context);
  final store = services.store;
  if (store is! SqliteStore) return;

  final String? text;
  try {
    text = await BackupFiles.pick();
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(t('restore_not_a_backup'))));
    return;
  }
  if (text == null || !context.mounted) return;

  final BackupContents backup;
  try {
    backup = readBackup(text, currentSchemaVersion: SqliteStore.databaseVersion);
  } on BackupException catch (e) {
    final key = switch (e.problem) {
      BackupProblem.notABackup => 'restore_not_a_backup',
      BackupProblem.noTables => 'restore_no_tables',
      BackupProblem.newerApp => 'restore_newer_app',
    };
    messenger.showSnackBar(SnackBar(content: Text(t(key))));
    return;
  }

  final when = backup.createdAt?.toLocal();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(t('restore_confirm_title')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (when != null)
            Text(t('restore_made_on')
                .replaceFirst('{date}', formatDate(when, locale))
                .replaceFirst('{time}', formatTime(when, locale))),
          const SizedBox(height: Space.sm),
          Text(t('restore_counts')
              .replaceFirst('{transactions}', formatCount(backup.rowsIn('transactions'), locale))
              .replaceFirst('{products}', formatCount(backup.rowsIn('products'), locale))
              .replaceFirst('{customers}', formatCount(backup.rowsIn('customers'), locale))),
          const SizedBox(height: Space.md),
          Text(
            t('restore_warning'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(t('cancel'))),
        FilledButton(
          key: const Key('confirm_restore'),
          style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(t('restore_replace')),
        ),
      ],
    ),
  );
  if (confirmed != true) return;

  try {
    await restoreBackup(store.database, backup);
  } catch (_) {
    services.diagnostics.record(
      level: 'error',
      category: 'backup',
      operation: 'restore',
      message: 'Restore failed; records unchanged',
    );
    messenger.showSnackBar(SnackBar(content: Text(t('restore_failed'))));
    return;
  }
  services.diagnostics.record(level: 'info', category: 'backup', operation: 'restore', message: 'Backup restored');
  messenger.showSnackBar(SnackBar(content: Text(t('restore_done'))));
  services.dataReloads.value++;
}
