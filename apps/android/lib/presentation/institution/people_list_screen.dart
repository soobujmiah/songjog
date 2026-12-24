import 'package:flutter/material.dart';

import '../../domain/models/change_entry.dart';

import '../../app/app_services.dart';
import '../../domain/models/class_setup.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';
import 'person_detail_screen.dart';

/// Students, patients or members, depending on the workspace type.
/// With [pickMode] the screen returns the tapped person instead of opening it.
class PeopleListScreen extends StatefulWidget {
  const PeopleListScreen({
    super.key,
    required this.services,
    required this.workspace,
    this.locale = AppLocale.bangla,
    this.pickMode = false,
    this.groupId,
    this.programId,
    this.title,
  });

  final AppServices services;
  final WorkspaceProfile workspace;
  final AppLocale locale;
  final bool pickMode;
  final String? groupId;

  /// Lists only people admitted to this program.
  final String? programId;

  /// Overrides the default title (for example a program's name).
  final String? title;

  @override
  State<PeopleListScreen> createState() => _PeopleListScreenState();
}

class _PeopleListScreenState extends State<PeopleListScreen> {
  final _search = TextEditingController();
  List<Person> _people = const [];
  Map<String, String> _groupNames = const {};
  bool _loading = true;
  bool _failed = false;
  bool _showArchived = false;

  String t(String key) => AppText.get(widget.locale, key);
  PersonKind get _kind => widget.workspace.personKind!;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final repo = widget.services.institution;
      final people = await repo.getPeople(
        includeArchived: _showArchived,
        groupId: widget.groupId,
        programId: widget.programId,
      );
      final groups = await repo.getGroups();
      if (!mounted) return;
      setState(() {
        _people = people;
        _groupNames = {for (final g in groups) g.id: g.name};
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

  List<Person> get _filtered {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return _people;
    return _people
        .where((p) =>
            p.name.toLowerCase().contains(q) ||
            (p.phone ?? '').contains(q) ||
            (p.identifier ?? '').toLowerCase().contains(q))
        .toList();
  }

  Future<void> _add() async {
    final created = await Navigator.of(context).push<Person>(
      MaterialPageRoute<Person>(
        builder: (_) => PersonFormScreen(
          services: widget.services,
          workspace: widget.workspace,
          locale: widget.locale,
          initialGroupId: widget.groupId,
        ),
      ),
    );
    if (created == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('person_saved'))));
    if (widget.pickMode) {
      Navigator.of(context).pop(created);
      return;
    }
    await _load();
  }

  Future<void> _tap(Person person) async {
    if (widget.pickMode) {
      Navigator.of(context).pop(person);
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PersonDetailScreen(
          services: widget.services,
          workspace: widget.workspace,
          personId: person.id,
          locale: widget.locale,
        ),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.pickMode ? t('choose_${_kind.name}') : (widget.title ?? t('people_${_kind.name}'));
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (!widget.pickMode)
            IconButton(
              tooltip: _showArchived ? t('hide_archived') : t('show_archived'),
              icon: Icon(_showArchived ? Icons.inventory_2 : Icons.inventory_2_outlined),
              onPressed: () {
                setState(() => _showArchived = !_showArchived);
                _load();
              },
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: Text(t('add_${_kind.name}')),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _failed
                ? LoadFailure(message: t('list_load_failed'), retryLabel: t('retry'), onRetry: _load)
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.sm),
                        child: TextField(
                          controller: _search,
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.search),
                            hintText: t('search_people'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      Expanded(child: _list()),
                    ],
                  ),
      ),
    );
  }

  Widget _list() {
    final people = _filtered;
    if (_people.isEmpty) {
      return EmptyState(
        icon: Icons.people_outline,
        title: t('no_people_${_kind.name}'),
        message: t('no_people_hint'),
      );
    }
    if (people.isEmpty) {
      return EmptyState(icon: Icons.search_off, title: t('no_search_results'));
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: people.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final p = people[index];
        final details = <String>[
          if (p.identifier != null && p.identifier!.isNotEmpty) p.identifier!,
          if (p.groupId != null && _groupNames[p.groupId] != null) _groupNames[p.groupId]!,
          if (p.phone != null && p.phone!.isNotEmpty) p.phone!,
        ];
        return ListTile(
          minVerticalPadding: Space.sm,
          leading: CircleAvatar(child: Text(p.name.characters.first.toUpperCase())),
          title: Text(p.name),
          subtitle: details.isEmpty ? null : Text(details.join(' · ')),
          trailing: p.active ? const Icon(Icons.chevron_right) : Text(t('archived')),
          onTap: () => _tap(p),
        );
      },
    );
  }
}

/// Adds a person. Only the name is required.
class PersonFormScreen extends StatefulWidget {
  const PersonFormScreen({
    super.key,
    required this.services,
    required this.workspace,
    this.locale = AppLocale.bangla,
    this.initialGroupId,
    this.existing,
  });

  final AppServices services;
  final WorkspaceProfile workspace;
  final AppLocale locale;
  final String? initialGroupId;

  /// When given, the form edits this person instead of adding one.
  final Person? existing;

  @override
  State<PersonFormScreen> createState() => _PersonFormScreenState();
}

class _PersonFormScreenState extends State<PersonFormScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _identifier = TextEditingController();
  final _guardian = TextEditingController();
  final _note = TextEditingController();
  List<PersonGroup> _groups = const [];
  String? _groupId;
  bool _saving = false;

  String t(String key) => AppText.get(widget.locale, key);
  PersonKind get _kind => widget.workspace.personKind!;
  bool get _usesGroups => widget.workspace.has(WorkspaceModule.groups);

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _groupId = p?.groupId ?? widget.initialGroupId;
    if (p != null) {
      _name.text = p.name;
      _phone.text = p.phone ?? '';
      _identifier.text = p.identifier ?? '';
      _guardian.text = p.guardianName ?? '';
      _note.text = p.note ?? '';
    }
    _name.addListener(() => setState(() {}));
    if (_usesGroups) {
      widget.services.institution.getGroups().then((groups) {
        if (mounted) setState(() => _groups = groups);
      });
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _identifier, _guardian, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _clean(TextEditingController c) {
    final value = c.text.trim();
    return value.isEmpty ? null : value;
  }

  Map<String, String> _snapshot(Person p) {
    final kind = _kind.name;
    String? group;
    for (final g in _groups) {
      if (g.id == p.groupId) group = g.name;
    }
    return snapshot({
      'person_name': p.name,
      'identifier_$kind': p.identifier,
      'phone': p.phone,
      'guardian_$kind': p.guardianName,
      'group_$kind': group ?? p.groupId,
      'note': p.note,
    });
  }

  /// Warns when the chosen class has no seat left; the owner may still go on.
  Future<bool> _seatOk() async {
    final groupId = _groupId;
    if (groupId == null || widget.existing?.groupId == groupId) return true;
    final seats = (await widget.services.classSetup()).group(groupId).seats;
    if (seats == null) return true;
    final taken = (await widget.services.institution.getPeople(groupId: groupId)).length;
    if (!seatsFull(seats, taken) || !mounted) return true;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('seats_full')),
        content: Text(t('seats_full_confirm')
            .replaceFirst('{taken}', formatCount(taken, widget.locale))
            .replaceFirst('{seats}', formatCount(seats, widget.locale))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
          FilledButton(key: const Key('seats_add_anyway'), onPressed: () => Navigator.pop(ctx, true), child: Text(t('seats_add_anyway'))),
        ],
      ),
    );
    return go == true;
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _saving) return;
    if (!await _seatOk()) return;
    setState(() => _saving = true);
    final old = widget.existing;
    final person = Person(
      id: old?.id ?? newLocalId('person'),
      name: name,
      createdAt: old?.createdAt ?? DateTime.now(),
      phone: _clean(_phone),
      identifier: _clean(_identifier),
      guardianName: _clean(_guardian),
      groupId: _groupId,
      note: _clean(_note),
      active: old?.active ?? true,
      programId: old?.programId,
    );
    try {
      await widget.services.institution.savePerson(person);
      final changes = widget.services.changes;
      if (old == null) {
        await changes.added('person', person.id, label: person.name, fields: _snapshot(person));
      } else {
        await changes.edited('person', person.id, label: person.name, before: _snapshot(old), after: _snapshot(person));
      }
      if (mounted) Navigator.of(context).pop(person);
    } catch (_) {
      widget.services.diagnostics.record(
        level: 'error',
        category: 'database',
        operation: 'person_save',
        message: 'Person could not be saved',
      );
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('save_failed'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final kind = _kind.name;
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? t('add_$kind') : t('edit_details'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            TextField(
              key: const Key('person_form_name'),
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: '${t('person_name')} *',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: Space.md),
            TextField(
              key: const Key('person_form_identifier'),
              controller: _identifier,
              decoration: InputDecoration(labelText: t('identifier_$kind'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: t('phone'), border: const OutlineInputBorder()),
            ),
            if (_kind != PersonKind.member) ...[
              const SizedBox(height: Space.md),
              TextField(
                controller: _guardian,
                decoration: InputDecoration(labelText: t('guardian_$kind'), border: const OutlineInputBorder()),
              ),
            ],
            if (_usesGroups) ...[
              const SizedBox(height: Space.md),
              DropdownButtonFormField<String?>(
                initialValue: _groupId,
                decoration: InputDecoration(labelText: t('group_$kind'), border: const OutlineInputBorder()),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text(t('no_group'))),
                  for (final g in _groups) DropdownMenuItem<String?>(value: g.id, child: Text(g.name)),
                ],
                onChanged: (value) => setState(() => _groupId = value),
              ),
            ],
            const SizedBox(height: Space.md),
            TextField(
              controller: _note,
              maxLines: 2,
              decoration: InputDecoration(labelText: t('note'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.lg),
            FilledButton(
              key: const Key('person_form_save'),
              onPressed: _name.text.trim().isEmpty || _saving ? null : _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}
