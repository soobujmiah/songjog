import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/academic_records.dart';
import '../../domain/models/class_setup.dart';
import '../../domain/models/institution_records.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// A class or batch's seats, class teacher, room and subjects. Exams for
/// the class start from these subjects.
class GroupSetupScreen extends StatefulWidget {
  const GroupSetupScreen({super.key, required this.services, required this.group, this.locale = AppLocale.bangla});

  final AppServices services;
  final PersonGroup group;
  final AppLocale locale;

  @override
  State<GroupSetupScreen> createState() => _GroupSetupScreenState();
}

class _SubjectBoxes {
  _SubjectBoxes([ExamSubject? s])
      : name = TextEditingController(text: s?.name ?? ''),
        full = TextEditingController(text: s == null ? '100' : '${s.fullMarks}'),
        pass = TextEditingController(text: s == null ? '33' : '${s.passMarks}');

  final TextEditingController name;
  final TextEditingController full;
  final TextEditingController pass;

  void dispose() {
    name.dispose();
    full.dispose();
    pass.dispose();
  }
}

class _GroupSetupScreenState extends State<GroupSetupScreen> {
  ClassSetupBook? _book;
  final _seats = TextEditingController();
  final _teacher = TextEditingController();
  final _room = TextEditingController();
  final _fee = TextEditingController();
  final List<_SubjectBoxes> _subjects = [];
  int _taken = 0;
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final book = await widget.services.classSetup();
    final people = await widget.services.institution.getPeople(groupId: widget.group.id);
    if (!mounted) return;
    final setup = book.group(widget.group.id);
    _seats.text = setup.seats == null ? '' : '${setup.seats}';
    _teacher.text = setup.teacher ?? '';
    _room.text = setup.room ?? '';
    _fee.text = setup.monthlyFeeMinor == null ? '' : minorToTaka(setup.monthlyFeeMinor!);
    _subjects.addAll([for (final s in setup.subjects) _SubjectBoxes(s)]);
    setState(() {
      _book = book;
      _taken = people.length;
    });
  }

  @override
  void dispose() {
    _seats.dispose();
    _teacher.dispose();
    _room.dispose();
    _fee.dispose();
    for (final s in _subjects) {
      s.dispose();
    }
    super.dispose();
  }

  Map<String, String> _fields(GroupSetup g) => {
        'seats': g.seats == null ? '' : formatCount(g.seats!, widget.locale),
        'class_teacher': g.teacher ?? '',
        'class_room': g.room ?? '',
        'subjects': g.subjects.map((s) => s.name).join(', '),
        'class_monthly_fee': g.monthlyFeeMinor == null ? '' : formatMoney(g.monthlyFeeMinor!, widget.locale),
      };

  Future<void> _save() async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final seatsText = toLatinDigits(_seats.text.trim());
    final seats = seatsText.isEmpty ? null : int.tryParse(seatsText);
    if (seatsText.isNotEmpty && (seats == null || seats <= 0)) {
      setState(() => _error = t('seats_invalid'));
      return;
    }
    int? fee;
    if (_fee.text.trim().isNotEmpty) {
      try {
        fee = takaToMinor(_fee.text.trim());
      } on FormatException {
        fee = null;
      }
      if (fee == null || fee <= 0) {
        setState(() => _error = t('amount_invalid'));
        return;
      }
    }
    final subjects = <ExamSubject>[];
    for (final row in _subjects) {
      final name = row.name.text.trim();
      if (name.isEmpty) continue;
      final full = int.tryParse(toLatinDigits(row.full.text.trim()));
      final pass = int.tryParse(toLatinDigits(row.pass.text.trim()));
      if (full == null || pass == null || full <= 0 || pass < 0 || pass > full) {
        setState(() => _error = t('exam_marks_invalid'));
        return;
      }
      subjects.add(ExamSubject(name: name, fullMarks: full, passMarks: pass));
    }
    final before = _book!.group(widget.group.id);
    final setup = GroupSetup(
      seats: seats,
      teacher: _teacher.text.trim().isEmpty ? null : _teacher.text.trim(),
      room: _room.text.trim().isEmpty ? null : _room.text.trim(),
      subjects: subjects,
      monthlyFeeMinor: fee,
    );
    final book = _book!.withGroup(widget.group.id, setup);
    final messenger = ScaffoldMessenger.of(context);
    await widget.services.saveClassSetup(book);
    await widget.services.changes.edited('group', widget.group.id,
        label: widget.group.name, before: _fields(before), after: _fields(setup));
    if (!mounted) return;
    setState(() {
      _book = book;
      _error = null;
    });
    messenger.showSnackBar(SnackBar(content: Text(t('group_setup_saved'))));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final seats = int.tryParse(toLatinDigits(_seats.text.trim()));
    return Scaffold(
      appBar: AppBar(title: Text(widget.group.name)),
      body: _book == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(Space.md),
                children: [
                  ResponsiveGrid(children: [
                    StatTile(
                      icon: Icons.event_seat_outlined,
                      label: t('seats'),
                      value: seats == null
                          ? formatCount(_taken, widget.locale)
                          : '${formatCount(_taken, widget.locale)}/${formatCount(seats, widget.locale)}',
                      caption: seats == null
                          ? t('seats_not_set')
                          : seatsFull(seats, _taken)
                              ? t('seats_full')
                              : t('seats_left').replaceFirst('{count}', formatCount(seats - _taken, widget.locale)),
                    ),
                    StatTile(
                      icon: Icons.menu_book_outlined,
                      label: t('subjects'),
                      value: formatCount(_subjects.where((s) => s.name.text.trim().isNotEmpty).length, widget.locale),
                    ),
                  ]),
                  const SizedBox(height: Space.md),
                  TextField(
                    key: const Key('group_seats'),
                    controller: _seats,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(labelText: t('seats_total'), helperText: t('seats_hint')),
                  ),
                  const SizedBox(height: Space.sm),
                  TextField(controller: _teacher, decoration: InputDecoration(labelText: t('class_teacher'))),
                  const SizedBox(height: Space.sm),
                  TextField(controller: _room, decoration: InputDecoration(labelText: t('class_room'))),
                  const SizedBox(height: Space.sm),
                  TextField(
                    key: const Key('group_monthly_fee'),
                    controller: _fee,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: t('class_monthly_fee'),
                      helperText: t('class_monthly_fee_hint'),
                      prefixText: widget.locale == AppLocale.bangla ? '৳ ' : 'BDT ',
                    ),
                  ),
                  SectionHeading(
                    t('subjects'),
                    action: TextButton.icon(
                      key: const Key('group_add_subject'),
                      onPressed: () => setState(() => _subjects.add(_SubjectBoxes())),
                      icon: const Icon(Icons.add),
                      label: Text(t('exam_add_subject')),
                    ),
                  ),
                  if (_subjects.isEmpty) Text(t('subjects_hint'), style: text.bodySmall),
                  for (var i = 0; i < _subjects.length; i++)
                    Card(
                      margin: const EdgeInsets.only(bottom: Space.sm),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, 0, Space.sm),
                        child: Column(children: [
                          Row(children: [
                            Expanded(
                              child: TextField(
                                key: Key('group_subject_$i'),
                                controller: _subjects[i].name,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(labelText: t('routine_subject'), isDense: true),
                              ),
                            ),
                            IconButton(
                              tooltip: t('exam_remove_subject'),
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: () => setState(() => _subjects.removeAt(i).dispose()),
                            ),
                          ]),
                          const SizedBox(height: Space.xs),
                          Padding(
                            padding: const EdgeInsets.only(right: 48),
                            child: Row(children: [
                              Expanded(
                                child: TextField(
                                  controller: _subjects[i].full,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(labelText: t('exam_full_marks'), isDense: true),
                                ),
                              ),
                              const SizedBox(width: Space.sm),
                              Expanded(
                                child: TextField(
                                  controller: _subjects[i].pass,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(labelText: t('exam_pass_marks'), isDense: true),
                                ),
                              ),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  const SizedBox(height: Space.lg),
                  FilledButton(key: const Key('group_setup_save'), onPressed: _save, child: Text(t('save'))),
                ],
              ),
            ),
    );
  }
}
