import 'package:flutter/material.dart';

import '../../domain/models/change_entry.dart';

import '../../app/app_services.dart';
import '../../domain/models/academic_records.dart';
import '../../domain/models/institution_records.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// Weekly class routine, one class at a time. Two periods of the same
/// class may not overlap on the same day.
class RoutineScreen extends StatefulWidget {
  const RoutineScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<RoutineScreen> createState() => _RoutineScreenState();
}

/// Saturday-first week, as schools in Bangladesh use.
const routineWeek = [
  DateTime.saturday,
  DateTime.sunday,
  DateTime.monday,
  DateTime.tuesday,
  DateTime.wednesday,
  DateTime.thursday,
  DateTime.friday,
];

String minuteLabel(int minute, AppLocale locale) =>
    formatTime(DateTime(2000, 1, 1, minute ~/ 60, minute % 60), locale);

class _RoutineScreenState extends State<RoutineScreen> {
  List<PersonGroup> _groups = const [];
  String? _groupId;
  List<RoutineSlot> _slots = const [];
  bool _loading = true;
  bool _failed = false;

  String t(String key) => AppText.get(widget.locale, key);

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
      final groups = await widget.services.institution.getGroups();
      final groupId = groups.any((g) => g.id == _groupId) ? _groupId : (groups.isEmpty ? null : groups.first.id);
      final slots = groupId == null ? const <RoutineSlot>[] : await widget.services.academic.getRoutine(groupId);
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _groupId = groupId;
        _slots = slots;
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

  Map<String, String> _snapshot(RoutineSlot s) => snapshot({
        'routine_subject': s.subject,
        'routine_day': t('weekday_${s.weekday}'),
        'routine_time': '${minuteLabel(s.startMinute, widget.locale)} – ${minuteLabel(s.endMinute, widget.locale)}',
        'routine_teacher': s.teacher,
        'routine_room': s.room,
      });

  Future<void> _addSlot([RoutineSlot? editing]) async {
    if (editing != null && !widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppText.get(widget.locale, 'staff_cannot_edit'))));
      return;
    }
    final groupId = _groupId;
    if (groupId == null) return;
    final slot = await showModalBottomSheet<RoutineSlot>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SlotSheet(locale: widget.locale, groupId: groupId, existing: _slots, editing: editing),
    );
    if (slot == null) return;
    await widget.services.academic.saveRoutineSlot(slot);
    if (editing == null) {
      await widget.services.changes.added('routine', slot.id, label: slot.subject, fields: _snapshot(slot));
    } else {
      await widget.services.changes.edited('routine', slot.id, label: slot.subject, before: _snapshot(editing), after: _snapshot(slot));
    }
    await _load();
  }

  Future<void> _remove(RoutineSlot slot) async {
    await widget.services.academic.removeRoutineSlot(slot.id);
    await widget.services.changes.action('routine', slot.id, ChangeAction.removed, label: slot.subject, fields: _snapshot(slot));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_failed) {
      body = LoadFailure(message: t('list_load_failed'), retryLabel: t('retry'), onRetry: _load);
    } else if (_groups.isEmpty) {
      body = EmptyState(icon: Icons.groups_outlined, title: t('routine_needs_class'), message: t('routine_needs_class_hint'));
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
        children: [
          DropdownButtonFormField<String>(
            key: ValueKey(_groupId),
            initialValue: _groupId,
            decoration: InputDecoration(labelText: t('routine_class'), border: const OutlineInputBorder()),
            items: [for (final g in _groups) DropdownMenuItem(value: g.id, child: Text(g.name))],
            onChanged: (value) {
              setState(() => _groupId = value);
              _load();
            },
          ),
          const SizedBox(height: Space.md),
          if (_slots.isEmpty) EmptyState(icon: Icons.schedule_outlined, title: t('routine_empty')),
          for (final day in routineWeek)
            if (_slots.any((s) => s.weekday == day)) ...[
              Padding(
                padding: const EdgeInsets.only(top: Space.md, bottom: Space.xs),
                child: Text(t('weekday_$day'), style: text.titleMedium),
              ),
              for (final slot in _slots.where((s) => s.weekday == day))
                Card(
                  child: ListTile(
                    onTap: () => _addSlot(slot),
                    title: Text(slot.subject),
                    subtitle: Text([
                      '${minuteLabel(slot.startMinute, widget.locale)} – ${minuteLabel(slot.endMinute, widget.locale)}',
                      if (slot.teacher != null) slot.teacher!,
                      if (slot.room != null) slot.room!,
                    ].join(' · ')),
                    trailing: IconButton(
                      tooltip: t('routine_remove'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _remove(slot),
                    ),
                  ),
                ),
            ],
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(t('class_routine'))),
      floatingActionButton: _groupId == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _addSlot,
              icon: const Icon(Icons.add),
              label: Text(t('routine_add')),
            ),
      body: SafeArea(child: body),
    );
  }
}

class _SlotSheet extends StatefulWidget {
  const _SlotSheet({required this.locale, required this.groupId, required this.existing, this.editing});

  final AppLocale locale;
  final String groupId;
  final List<RoutineSlot> existing;

  /// The period being edited, if any.
  final RoutineSlot? editing;

  @override
  State<_SlotSheet> createState() => _SlotSheetState();
}

class _SlotSheetState extends State<_SlotSheet> {
  final _subject = TextEditingController();
  final _teacher = TextEditingController();
  final _room = TextEditingController();
  int _weekday = DateTime.saturday;
  TimeOfDay _start = const TimeOfDay(hour: 10, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 10, minute: 45);
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  int _minutes(TimeOfDay time) => time.hour * 60 + time.minute;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _subject.text = e.subject;
      _teacher.text = e.teacher ?? '';
      _room.text = e.room ?? '';
      _weekday = e.weekday;
      _start = TimeOfDay(hour: e.startMinute ~/ 60, minute: e.startMinute % 60);
      _end = TimeOfDay(hour: e.endMinute ~/ 60, minute: e.endMinute % 60);
    }
    _subject.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _subject.dispose();
    _teacher.dispose();
    _room.dispose();
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final picked = await showTimePicker(context: context, initialTime: start ? _start : _end);
    if (picked == null) return;
    setState(() {
      if (start) {
        _start = picked;
      } else {
        _end = picked;
      }
      _error = null;
    });
  }

  void _submit() {
    if (_minutes(_end) <= _minutes(_start)) {
      setState(() => _error = t('routine_time_order'));
      return;
    }
    String? optional(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final slot = RoutineSlot(
      id: widget.editing?.id ?? newLocalId('slot'),
      groupId: widget.groupId,
      weekday: _weekday,
      startMinute: _minutes(_start),
      endMinute: _minutes(_end),
      subject: _subject.text.trim(),
      teacher: optional(_teacher),
      room: optional(_room),
    );
    final clash = widget.existing.where((o) => o.id != slot.id && slot.overlaps(o)).firstOrNull;
    if (clash != null) {
      setState(() => _error = t('routine_overlap').replaceFirst('{subject}', clash.subject));
      return;
    }
    Navigator.of(context).pop(slot);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.lg + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t(widget.editing == null ? 'routine_add' : 'edit_details'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: Space.md),
            DropdownButtonFormField<int>(
              initialValue: _weekday,
              decoration: InputDecoration(labelText: t('routine_day'), border: const OutlineInputBorder()),
              items: [for (final day in routineWeek) DropdownMenuItem(value: day, child: Text(t('weekday_$day')))],
              onChanged: (value) => setState(() => _weekday = value ?? _weekday),
            ),
            const SizedBox(height: Space.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pick(true),
                    child: Text('${t('routine_start')}: ${minuteLabel(_minutes(_start), widget.locale)}'),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pick(false),
                    child: Text('${t('routine_end')}: ${minuteLabel(_minutes(_end), widget.locale)}'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _subject,
              decoration: InputDecoration(labelText: t('routine_subject'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _teacher,
              decoration: InputDecoration(labelText: t('routine_teacher'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _room,
              decoration: InputDecoration(labelText: t('routine_room'), border: const OutlineInputBorder()),
            ),
            if (_error != null) ...[
              const SizedBox(height: Space.sm),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: Space.lg),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: _subject.text.trim().isEmpty ? null : _submit,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}
