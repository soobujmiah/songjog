import 'package:flutter/material.dart';

import '../common/change_history_screen.dart';

import '../../app/app_services.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import '../../domain/models/class_setup.dart';
import 'bulk_charge_screen.dart';
import 'group_setup_screen.dart';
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
  ClassSetupBook _setup = const ClassSetupBook();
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
      final setup = await widget.services.classSetup();
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _counts = counts;
        _setup = setup;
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

  Future<String?> _askName(String title, [String initial = '']) => showDialog<String>(
        context: context,
        builder: (_) => _GroupNameDialog(locale: widget.locale, title: title, initial: initial),
      );

  Future<void> _add() async {
    final name = await _askName(t('add_group_${_kind.name}'));
    if (name == null || name.isEmpty) return;
    final group = PersonGroup(id: newLocalId('group'), name: name);
    await widget.services.institution.saveGroup(group);
    await widget.services.changes.added('group', group.id, label: name, fields: {'group_name': name});
    await _load();
  }

  Future<void> _rename(PersonGroup g) async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppText.get(widget.locale, 'staff_cannot_edit'))));
      return;
    }
    final name = await _askName(t('edit_details'), g.name);
    if (name == null || name.isEmpty || name == g.name) return;
    await widget.services.institution.saveGroup(PersonGroup(id: g.id, name: name, note: g.note));
    await widget.services.changes.edited('group', g.id, label: name, before: {'group_name': g.name}, after: {'group_name': name});
    await _load();
  }

  /// Moves everyone in [from] to another class, as at the start of a new
  /// school year. Each move is logged on the person.
  Future<void> _promote(PersonGroup from) async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final targets = _groups.where((g) => g.id != from.id).toList();
    if (targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('promote_need_class'))));
      return;
    }
    final to = await showDialog<PersonGroup>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(t('promote_title').replaceFirst('{from}', from.name)),
        children: [
          for (final g in targets)
            SimpleDialogOption(key: Key('promote_to_${g.id}'), onPressed: () => Navigator.pop(ctx, g), child: Text(g.name)),
        ],
      ),
    );
    if (to == null || !mounted) return;
    final people = await widget.services.institution.getPeople(groupId: from.id);
    final seats = _setup.group(to.id).seats;
    final already = _counts[to.id] ?? 0;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('promote_confirm_title')),
        content: Text([
          t('promote_confirm')
              .replaceFirst('{count}', formatCount(people.length, widget.locale))
              .replaceFirst('{from}', from.name)
              .replaceFirst('{to}', to.name),
          if (seats != null && already + people.length > seats)
            t('seats_full_confirm')
                .replaceFirst('{taken}', formatCount(already, widget.locale))
                .replaceFirst('{seats}', formatCount(seats, widget.locale)),
        ].join('\n\n')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
          FilledButton(key: const Key('promote_yes'), onPressed: () => Navigator.pop(ctx, true), child: Text(t('promote_move'))),
        ],
      ),
    );
    if (ok != true) return;
    final group = 'group_${_kind.name}';
    for (final p in people) {
      await widget.services.institution.savePerson(Person(
        id: p.id,
        name: p.name,
        createdAt: p.createdAt,
        phone: p.phone,
        identifier: p.identifier,
        guardianName: p.guardianName,
        groupId: to.id,
        note: p.note,
        active: p.active,
        programId: p.programId,
      ));
      await widget.services.changes.edited('person', p.id, label: p.name, before: {group: from.name}, after: {group: to.name});
    }
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(t('promote_done').replaceFirst('{count}', formatCount(people.length, widget.locale)).replaceFirst('{to}', to.name)),
    ));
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
                            subtitle: Text([
                              _setup.group(g.id).seats == null
                                  ? t('people_count_${_kind.name}')
                                      .replaceFirst('{count}', formatCount(_counts[g.id] ?? 0, widget.locale))
                                  : t('seats_used')
                                      .replaceFirst('{taken}', formatCount(_counts[g.id] ?? 0, widget.locale))
                                      .replaceFirst('{seats}', formatCount(_setup.group(g.id).seats!, widget.locale)),
                              if (_setup.group(g.id).subjects.isNotEmpty)
                                t('subjects_count').replaceFirst('{count}', formatCount(_setup.group(g.id).subjects.length, widget.locale)),
                              if (_setup.group(g.id).teacher != null) _setup.group(g.id).teacher!,
                            ].join(' · ')),
                            trailing: PopupMenuButton<String>(
                              key: Key('group_menu_${g.id}'),
                              onSelected: (value) async {
                                switch (value) {
                                  case 'edit':
                                    await _rename(g);
                                  case 'promote':
                                    await _promote(g);
                                  case 'charge':
                                    await Navigator.of(context).push(MaterialPageRoute<void>(
                                      builder: (_) => BulkChargeScreen(services: widget.services, workspace: widget.workspace, locale: widget.locale, groupId: g.id),
                                    ));
                                  case 'setup':
                                    await Navigator.of(context).push(MaterialPageRoute<void>(
                                      builder: (_) => GroupSetupScreen(services: widget.services, group: g, locale: widget.locale),
                                    ));
                                    await _load();
                                  default:
                                    await Navigator.of(context).push(MaterialPageRoute<void>(
                                      builder: (_) => ChangeHistoryScreen(
                                        services: widget.services,
                                        locale: widget.locale,
                                        entity: 'group',
                                        entityId: g.id,
                                        title: g.name,
                                      ),
                                    ));
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(value: 'setup', child: Text(t('group_setup'))),
                                PopupMenuItem(value: 'charge', child: Text(t('bulk_charge_class'))),
                                PopupMenuItem(value: 'promote', child: Text(t('promote_menu_${_kind.name}'))),
                                PopupMenuItem(value: 'edit', child: Text(t('edit_details'))),
                                PopupMenuItem(value: 'history', child: Text(t('change_history'))),
                              ],
                            ),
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

class _GroupNameDialog extends StatefulWidget {
  const _GroupNameDialog({required this.locale, required this.title, required this.initial});

  final AppLocale locale;
  final String title;
  final String initial;

  @override
  State<_GroupNameDialog> createState() => _GroupNameDialogState();
}

class _GroupNameDialogState extends State<_GroupNameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          key: const Key('group_name_field'),
          controller: _controller,
          autofocus: true,
          decoration: InputDecoration(labelText: t('group_name')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(
            key: const Key('group_name_save'),
            onPressed: () => Navigator.pop(context, _controller.text.trim()),
            child: Text(t('save')),
          ),
        ],
      );
}
