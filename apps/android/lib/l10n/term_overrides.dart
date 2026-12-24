import 'dart:convert';

import '../data/settings/key_value_settings.dart';
import '../domain/workspace/workspace_profile.dart';
import 'app_text.dart';

/// The owner's own names for labels, kept with the business data so they
/// travel in the backup. Each language keeps its own names, so the Bangla
/// version stays fully Bangla and the English version fully English.
class TermOverrides {
  const TermOverrides._();

  static const storageKey = 'term_overrides';

  static Future<Map<AppLocale, Map<String, String>>> read(KeyValueSettings settings) async {
    final raw = await settings.read(storageKey);
    final result = {for (final l in AppLocale.values) l: <String, String>{}};
    if (raw == null) return result;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return result;
      for (final l in AppLocale.values) {
        final names = decoded[l.name];
        if (names is! Map) continue;
        for (final entry in names.entries) {
          final key = entry.key;
          final value = entry.value;
          // Only labels the app knows, and only names that keep the language pure.
          if (key is String &&
              value is String &&
              AppText.values[l]!.containsKey(key) &&
              purityProblem(l, value) == null) {
            result[l]![key] = value.trim();
          }
        }
      }
    } on FormatException {
      return result;
    }
    return result;
  }

  /// Reads the stored names and puts them into use.
  static Future<void> apply(KeyValueSettings settings) async => AppText.setOverrides(await read(settings));

  static Future<void> save(KeyValueSettings settings, Map<AppLocale, Map<String, String>> names) async {
    await settings.write(storageKey, jsonEncode({for (final e in names.entries) e.key.name: e.value}));
    AppText.setOverrides(names);
  }

  /// Why [value] can't be used as a name in [locale], or null when it can.
  static String? purityProblem(AppLocale locale, String value) {
    final text = value.trim();
    if (text.isEmpty) return 'rename_empty';
    if (text.length > 60) return 'rename_too_long';
    if (text.contains('{') || text.contains('}')) return 'rename_braces';
    if (locale == AppLocale.bangla && RegExp('[A-Za-z]').hasMatch(text)) return 'rename_bangla_only';
    if (locale == AppLocale.english && RegExp('[\u0980-\u09FF]').hasMatch(text)) return 'rename_english_only';
    return null;
  }

  /// Labels the owner of [workspace] can rename, in the order shown.
  static List<String> renamableKeys(WorkspaceProfile workspace) {
    final kind = workspace.personKind?.name;
    final keys = <String>[
      if (kind != null)
        for (final base in [
          'people',
          'add',
          'no_people',
          'groups',
          'group',
          'add_group',
          'identifier',
          'guardian',
          'collect',
          'add_charge',
          'outstanding',
          'default_purpose',
        ])
          '${base}_$kind',
      for (final m in workspace.modules) 'module_${m.name}',
    ];
    return [for (final k in keys) if (AppText.values[AppLocale.bangla]!.containsKey(k)) k];
  }
}
