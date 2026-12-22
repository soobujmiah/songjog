import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import 'people_list_screen.dart';

/// Classes, sections and batches (education) or committees (organizations).
class GroupListScreen extends StatefulWidget {
  const GroupListScreen({
    super.key,
    required this.services,
    required this.workspace,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final WorkspaceProfile workspace;
  final AppLocale locale;

  @override
  State<GroupListScreen> createState() => _GroupListScreenState();
}

class _GroupListScreenState extends State<GroupListScreen> {
  List<PersonGroup> _groups = const [];
  Map<String, int> _counts = const {};
  bool _loading = true;
  bool _failed = false;

  String t(String key) => AppText.get(widget.locale, key);
  PersonKind get _kind => widget.workspace.personKind!;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final repo = widget.services.institution;
      final groups = await repo.getGroups();
      final people = await repo.getPeople();
      final counts = <String, int>{};
      for (final p in people) {
        if (p.groupId != null) counts[p.groupId!] = (counts[p.groupId!] ?? 0) + 1;
      }
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _counts = counts;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _add() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('add_group_${_kind.name}')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: t('group_name')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: Text(t('save'))),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    await widget.services.institution.saveGroup(PersonGroup(id: newLocalId('group'), name: name));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('groups_${_kind.name}'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(t('add_group_${_kind.name}')),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _failed
                ? LoadFailure(message: t('list_load_failed'), retryLabel: t('retry'), onRetry: _load)
                : _groups.isEmpty
                    ? EmptyState(icon: Icons.groups_outlined, title: t('no_groups'), message: t('no_groups_hint'))
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 96),
                        itemCount: _groups.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final g = _groups[index];
                          return ListTile(
                            leading: const Icon(Icons.groups_outlined),
                            title: Text(g.name),
                            subtitle: Text(t('people_count_${_kind.name}')
                                .replaceFirst('{count}', formatCount(_counts[g.id] ?? 0, widget.locale))),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () async {
                              await Navigator.of(context).push(MaterialPageRoute<void>(
                                builder: (_) => PeopleListScreen(
                                  services: widget.services,
                                  workspace: widget.workspace,
                                  locale: widget.locale,
                                  groupId: g.id,
                                ),
                              ));
                              await _load();
                            },
                          );
                        },
                      ),
      ),
    );
  }
}
