import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../data/institution/institution_repository.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/workspace/workspace_profile.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// Daily attendance for students (education) or members (meetings).
/// Re-saving a day corrects that day only; other days stay as recorded.
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({
    super.key,
    required this.services,
    required this.workspace,
    this.locale = AppLocale.bangla,
    this.initialDay,
  });

  final AppServices services;
  final WorkspaceProfile workspace;
  final AppLocale locale;
  final DateTime? initialDay;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  late DateTime _day = dayOf(widget.initialDay ?? DateTime.now());
  List<PersonGroup> _groups = const [];
  String? _groupId;
  List<Person> _people = const [];
  Map<String, AttendanceStatus> _statuses = {};
  bool _loading = true;
  bool _failed = false;
  bool _saving = false;
  bool _dirty = false;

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
      final people = await repo.getPeople(groupId: _groupId);
      final saved = await repo.getAttendance(_day);
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _people = people;
        _statuses = {for (final p in people) if (saved[p.id] != null) p.id: saved[p.id]!};
        _loading = false;
        _dirty = false;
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

  Future<void> _pickDay() async {
    final today = dayOf(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(today.year - 2),
      lastDate: today,
    );
    if (picked == null) return;
    _day = dayOf(picked);
    await _load();
  }

  void _markAll(AttendanceStatus status) {
    setState(() {
      for (final p in _people) {
        _statuses[p.id] = status;
      }
      _dirty = true;
    });
  }

  Future<void> _save() async {
    if (_statuses.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.services.institution.saveAttendance(_day, Map.of(_statuses));
      if (!mounted) return;
      setState(() {
        _saving = false;
        _dirty = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('attendance_saved'))));
    } catch (_) {
      widget.services.diagnostics.record(
        level: 'error',
        category: 'database',
        operation: 'attendance_save',
        message: 'Attendance could not be saved',
      );
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('save_failed'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final present = _statuses.values
        .where((s) => s == AttendanceStatus.present || s == AttendanceStatus.late)
        .length;
    return Scaffold(
      appBar: AppBar(title: Text(t('take_attendance'))),
      bottomNavigationBar: _people.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(Space.md),
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                  onPressed: _statuses.isEmpty || _saving || !_dirty ? null : _save,
                  child: Text(t('save_attendance')),
                ),
              ),
            ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _failed
                ? LoadFailure(message: t('list_load_failed'), retryLabel: t('retry'), onRetry: _load)
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, 0),
                        child: Wrap(
                          spacing: Space.sm,
                          runSpacing: Space.sm,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _pickDay,
                              icon: const Icon(Icons.calendar_today_outlined),
                              label: Text(formatDate(_day, widget.locale)),
                            ),
                            if (widget.workspace.has(WorkspaceModule.groups) && _groups.isNotEmpty)
                              DropdownButton<String?>(
                                value: _groupId,
                                items: [
                                  DropdownMenuItem<String?>(value: null, child: Text(t('all_groups'))),
                                  for (final g in _groups)
                                    DropdownMenuItem<String?>(value: g.id, child: Text(g.name)),
                                ],
                                onChanged: (value) {
                                  _groupId = value;
                                  _load();
                                },
                              ),
                          ],
                        ),
                      ),
                      if (_people.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  t('attendance_progress')
                                      .replaceFirst('{present}', formatCount(present, widget.locale))
                                      .replaceFirst('{marked}', formatCount(_statuses.length, widget.locale))
                                      .replaceFirst('{total}', formatCount(_people.length, widget.locale)),
                                ),
                              ),
                              TextButton(
                                onPressed: () => _markAll(AttendanceStatus.present),
                                child: Text(t('mark_all_present')),
                              ),
                            ],
                          ),
                        ),
                      Expanded(
                        child: _people.isEmpty
                            ? EmptyState(icon: Icons.people_outline, title: t('no_people_${_kind.name}'))
                            : ListView.separated(
                                itemCount: _people.length,
                                separatorBuilder: (_, _) => const Divider(height: 1),
                                itemBuilder: (context, index) => _row(_people[index]),
                              ),
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _row(Person person) {
    final status = _statuses[person.id];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(person.name, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: Space.xs),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.xs,
            children: [
              for (final s in AttendanceStatus.values)
                ChoiceChip(
                  label: Text(t('attendance_${s.name}')),
                  selected: status == s,
                  onSelected: (_) => setState(() {
                    _statuses[person.id] = s;
                    _dirty = true;
                  }),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
