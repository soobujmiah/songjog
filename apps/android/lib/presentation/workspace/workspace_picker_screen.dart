import 'package:flutter/material.dart';

import '../../app/workspace_directory.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import '../organization/organization_page_screens.dart' show orgTypeLabel;

/// The organizations kept on this phone: open one, or start a new one.
/// Each keeps its own records; leaving one deletes nothing.
class WorkspacePickerScreen extends StatefulWidget {
  const WorkspacePickerScreen({super.key, this.locale = AppLocale.bangla});

  final AppLocale locale;

  @override
  State<WorkspacePickerScreen> createState() => _WorkspacePickerScreenState();
}

class _WorkspacePickerScreenState extends State<WorkspacePickerScreen> {
  WorkspaceDirectory? _dir;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    WorkspaceDirectory.load().then((d) {
      if (mounted) setState(() => _dir = d);
    });
  }

  Future<void> _open(WorkspaceEntry entry) async {
    final dir = _dir!;
    dir.activeId = entry.id;
    await dir.save();
    AppRestart.request();
  }

  Future<void> _new() async {
    final dir = _dir!;
    dir.add();
    await dir.save();
    AppRestart.request();
  }

  @override
  Widget build(BuildContext context) {
    final dir = _dir;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(t('workspaces_title'))),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('workspace_new'),
        onPressed: dir == null ? null : _new,
        icon: const Icon(Icons.add_business_outlined),
        label: Text(t('workspace_new')),
      ),
      body: dir == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
              children: [
                Text(t('workspaces_hint'), style: text.bodyMedium),
                const SizedBox(height: Space.md),
                for (final e in dir.entries)
                  Card(
                    margin: const EdgeInsets.only(bottom: Space.sm),
                    child: ListTile(
                      key: Key('workspace_${e.id}'),
                      leading: CircleAvatar(child: Text(e.name.isEmpty ? '?' : e.name.characters.first)),
                      title: Text(e.name.isEmpty ? t('workspace_unnamed') : e.name),
                      subtitle: Text(orgTypeLabel(e.type, widget.locale)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _open(e),
                    ),
                  ),
              ],
            ),
    );
  }
}
