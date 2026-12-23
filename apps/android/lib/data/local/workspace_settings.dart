import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/workspace/workspace_profile.dart';

/// Device settings for the workspace that are not business records, such
/// as the modules an "other" organization picked for its dashboard.
abstract interface class WorkspaceSettings {
  /// Null until the owner has picked; an empty list is never stored.
  Future<List<WorkspaceModule>?> customModules();
  Future<void> saveCustomModules(List<WorkspaceModule> modules);
}

class InMemoryWorkspaceSettings implements WorkspaceSettings {
  InMemoryWorkspaceSettings([this._modules]);

  List<WorkspaceModule>? _modules;

  @override
  Future<List<WorkspaceModule>?> customModules() async => _modules;

  @override
  Future<void> saveCustomModules(List<WorkspaceModule> modules) async {
    if (modules.isEmpty) throw ArgumentError('Pick at least one module.');
    _modules = List.unmodifiable(modules);
  }
}

class PreferencesWorkspaceSettings implements WorkspaceSettings {
  static const _key = 'songjog_custom_modules';

  @override
  Future<List<WorkspaceModule>?> customModules() async {
    final prefs = await SharedPreferences.getInstance();
    final names = prefs.getStringList(_key);
    if (names == null) return null;
    // Unknown names (from a newer version) are skipped, not fatal.
    final modules = [
      for (final name in names)
        for (final module in WorkspaceModule.values)
          if (module.name == name) module,
    ];
    return modules.isEmpty ? null : modules;
  }

  @override
  Future<void> saveCustomModules(List<WorkspaceModule> modules) async {
    if (modules.isEmpty) throw ArgumentError('Pick at least one module.');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, [for (final m in modules) m.name]);
  }
}

/// Keeps the picked modules inside the organization's own database, so each
/// organization on the phone has its own dashboard.
class KeyValueWorkspaceSettings implements WorkspaceSettings {
  KeyValueWorkspaceSettings({required this.read, required this.write});

  static const key = 'custom_modules';

  final Future<String?> Function(String key) read;
  final Future<void> Function(String key, String value) write;

  @override
  Future<List<WorkspaceModule>?> customModules() async {
    final raw = await read(key);
    if (raw == null) return null;
    final modules = [
      for (final name in raw.split(','))
        for (final module in WorkspaceModule.values)
          if (module.name == name) module,
    ];
    return modules.isEmpty ? null : modules;
  }

  @override
  Future<void> saveCustomModules(List<WorkspaceModule> modules) async {
    if (modules.isEmpty) throw ArgumentError('Pick at least one module.');
    await write(key, [for (final m in modules) m.name].join(','));
  }
}
