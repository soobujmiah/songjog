import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/academic_records.dart';
import '../../domain/models/class_setup.dart';
import '../../domain/models/institution_records.dart';
import '../../l10n/app_text.dart';
import '../../domain/models/change_entry.dart';
import '../common/change_history_screen.dart';
import '../common/document_kit.dart';
import '../documents/academic_documents.dart';
import '../common/ui_kit.dart';

/// Exams of the institution, newest first.
class ExamListScreen extends StatefulWidget {
  const ExamListScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<ExamListScreen> createState() => _ExamListScreenState();
}

class _ExamListScreenState extends State<ExamListScreen> {
  List<Exam> _exams = const [];
  Map<String, String> _groupNames = const {};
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
      final exams = await widget.services.academic.getExams();
      final groups = await widget.services.institution.getGroups();
      if (!mounted) return;
      setState(() {
        _exams = exams;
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

  Future<void> _create() async {
    final groups = await widget.services.institution.getGroups();
    if (!mounted) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ExamFormScreen(services: widget.services, locale: widget.locale, groups: groups),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _edit(Exam exam) async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppText.get(widget.locale, 'staff_cannot_edit'))));
      return;
    }
    final groups = await widget.services.institution.getGroups();
    if (!mounted) return;
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
      builder: (_) => ExamFormScreen(services: widget.services, locale: widget.locale, groups: groups, existing: exam),
    ));
    if (saved == true) await _load();
  }

  Future<void> _history(Exam exam) => Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (_) => ChangeHistoryScreen(
          services: widget.services,
          locale: widget.locale,
          entity: 'exam',
          entityId: exam.id,
          title: exam.name,
        ),
      ));

  Future<void> _open(Exam exam) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ExamResultScreen(services: widget.services, locale: widget.locale, exam: exam),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_failed) {
      body = LoadFailure(message: t('list_load_failed'), retryLabel: t('retry'), onRetry: _load);
    } else if (_exams.isEmpty) {
      body = EmptyState(icon: Icons.assignment_outlined, title: t('exams_empty'), message: t('exams_empty_hint'));
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
        children: [
          for (final exam in _exams)
            Card(
              child: ListTile(
                leading: const Icon(Icons.assignment_outlined),
                title: Text(exam.name),
                subtitle: Text([
                  formatDate(exam.heldOn, widget.locale),
                  if (exam.groupId != null && _groupNames[exam.groupId] != null) _groupNames[exam.groupId]!,
                  t('exam_subject_count').replaceFirst('{count}', formatCount(exam.subjects.length, widget.locale)),
                ].join(' · ')),
                trailing: PopupMenuButton<String>(
                  key: Key('exam_menu_${exam.id}'),
                  onSelected: (value) => value == 'edit' ? _edit(exam) : _history(exam),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'edit', child: Text(t('edit_details'))),
                    PopupMenuItem(value: 'history', child: Text(t('change_history'))),
                  ],
                ),
                onTap: () => _open(exam),
              ),
            ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(t('exams_results'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: Text(t('exam_new')),
      ),
      body: SafeArea(child: body),
    );
  }
}

class _SubjectRow {
  _SubjectRow({String name = '', int full = 100, int pass = 33})
      : name = TextEditingController(text: name),
        full = TextEditingController(text: '$full'),
        pass = TextEditingController(text: '$pass');

  final TextEditingController name;
  final TextEditingController full;
  final TextEditingController pass;

  ExamSubject? toSubject() {
    final fullMarks = int.tryParse(toLatinDigits(full.text.trim()));
    final passMarks = int.tryParse(toLatinDigits(pass.text.trim()));
    if (name.text.trim().isEmpty || fullMarks == null || passMarks == null) return null;
    if (fullMarks <= 0 || passMarks < 0 || passMarks > fullMarks) return null;
    return ExamSubject(name: name.text.trim(), fullMarks: fullMarks, passMarks: passMarks);
  }

  void dispose() {
    name.dispose();
    full.dispose();
    pass.dispose();
  }
}

class ExamFormScreen extends StatefulWidget {
  const ExamFormScreen({
    super.key,
    required this.services,
    required this.groups,
    this.locale = AppLocale.bangla,
    this.existing,
  });

  final AppServices services;
  final List<PersonGroup> groups;
  final AppLocale locale;

  /// When given, the form edits this exam. Marks stay with subjects whose
  /// names are kept.
  final Exam? existing;

  @override
  State<ExamFormScreen> createState() => _ExamFormScreenState();
}

class _ExamFormScreenState extends State<ExamFormScreen> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final List<_SubjectRow> _rows = widget.existing == null
      ? [_SubjectRow()]
      : [
          for (final s in widget.existing!.subjects) _SubjectRow(name: s.name, full: s.fullMarks, pass: s.passMarks),
        ];
  late String? _groupId = widget.existing != null
      ? widget.existing!.groupId
      : (widget.groups.isEmpty ? null : widget.groups.first.id);
  late DateTime _heldOn = widget.existing?.heldOn ?? DateTime.now();
  String? _error;
  bool _saving = false;
  ClassSetupBook _setup = const ClassSetupBook();

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    widget.services.classSetup().then((book) {
      if (!mounted) return;
      setState(() => _setup = book);
      if (widget.existing == null) _fillFromClass(onlyIfBlank: true);
    });
  }

  /// Starts the subject list from the class's own subjects.
  void _fillFromClass({bool onlyIfBlank = false}) {
    final id = _groupId;
    if (id == null) return;
    final subjects = _setup.group(id).subjects;
    if (subjects.isEmpty) return;
    if (onlyIfBlank && _rows.any((r) => r.name.text.trim().isNotEmpty)) return;
    setState(() {
      for (final r in _rows) {
        r.dispose();
      }
      _rows
        ..clear()
        ..addAll([for (final s in subjects) _SubjectRow(name: s.name, full: s.fullMarks, pass: s.passMarks)]);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _heldOn,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _heldOn = picked);
  }

  Map<String, String> _snapshot(Exam e) {
    String? group;
    for (final g in widget.groups) {
      if (g.id == e.groupId) group = g.name;
    }
    return snapshot({
      'exam_name': e.name,
      'date': formatDate(e.heldOn, widget.locale),
      'group_student': group,
      for (final s in e.subjects)
        s.name: '${formatCount(s.fullMarks, widget.locale)} / ${formatCount(s.passMarks, widget.locale)}',
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final subjects = _rows.map((r) => r.toSubject()).toList();
    final names = subjects.whereType<ExamSubject>().map((s) => s.name).toSet();
    if (_name.text.trim().isEmpty) {
      setState(() => _error = t('exam_name_required'));
      return;
    }
    if (subjects.contains(null) || subjects.isEmpty) {
      setState(() => _error = t('exam_subject_invalid'));
      return;
    }
    if (names.length != subjects.length) {
      setState(() => _error = t('exam_subject_duplicate'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final exam = Exam(
        id: widget.existing?.id ?? newLocalId('exam'),
        name: _name.text.trim(),
        heldOn: _heldOn,
        groupId: _groupId,
        subjects: subjects.whereType<ExamSubject>().toList(),
      );
      await widget.services.academic.saveExam(exam);
      final old = widget.existing;
      if (old == null) {
        await widget.services.changes.added('exam', exam.id, label: exam.name, fields: _snapshot(exam));
      } else {
        await widget.services.changes.edited('exam', exam.id, label: exam.name, before: _snapshot(old), after: _snapshot(exam));
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = t('save_failed');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? t('exam_new') : t('edit_details'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            if (widget.existing != null) ...[
              Text(t('exam_edit_note'), style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: Space.md),
            ],
            TextField(
              controller: _name,
              decoration: InputDecoration(
                labelText: t('exam_name'),
                hintText: t('exam_name_hint'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: Space.md),
            if (widget.groups.isNotEmpty) ...[
              DropdownButtonFormField<String?>(
                initialValue: _groupId,
                decoration: InputDecoration(labelText: t('routine_class'), border: const OutlineInputBorder()),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text(t('exam_all_students'))),
                  for (final g in widget.groups) DropdownMenuItem<String?>(value: g.id, child: Text(g.name)),
                ],
                onChanged: (value) {
                  setState(() => _groupId = value);
                  _fillFromClass(onlyIfBlank: true);
                },
              ),
              const SizedBox(height: Space.md),
            ],
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event),
              label: Text('${t('exam_date')}: ${formatDate(_heldOn, widget.locale)}'),
            ),
            const SizedBox(height: Space.lg),
            Row(children: [
              Expanded(child: Text(t('exam_subjects'), style: Theme.of(context).textTheme.titleMedium)),
              if (_groupId != null && _setup.group(_groupId!).subjects.isNotEmpty)
                TextButton.icon(
                  key: const Key('exam_subjects_from_class'),
                  onPressed: _fillFromClass,
                  icon: const Icon(Icons.download_outlined),
                  label: Text(t('exam_subjects_from_class')),
                ),
            ]),
            const SizedBox(height: Space.sm),
            for (var i = 0; i < _rows.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _rows[i].name,
                        decoration: InputDecoration(labelText: t('routine_subject'), border: const OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: Space.xs),
                    Expanded(
                      child: TextField(
                        controller: _rows[i].full,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: t('exam_full_marks'), border: const OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: Space.xs),
                    Expanded(
                      child: TextField(
                        controller: _rows[i].pass,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: t('exam_pass_marks'), border: const OutlineInputBorder()),
                      ),
                    ),
                    IconButton(
                      tooltip: t('exam_remove_subject'),
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: _rows.length == 1
                          ? null
                          : () => setState(() => _rows.removeAt(i).dispose()),
                    ),
                  ],
                ),
              ),
            TextButton.icon(
              onPressed: () => setState(() => _rows.add(_SubjectRow())),
              icon: const Icon(Icons.add),
              label: Text(t('exam_add_subject')),
            ),
            if (_error != null) ...[
              const SizedBox(height: Space.sm),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: Space.md),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: _saving ? null : _save,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Students of the exam's class with their result. Tap a student to enter
/// marks; open the marksheet to print or share it.
class ExamResultScreen extends StatefulWidget {
  const ExamResultScreen({super.key, required this.services, required this.exam, this.locale = AppLocale.bangla});

  final AppServices services;
  final Exam exam;
  final AppLocale locale;

  @override
  State<ExamResultScreen> createState() => _ExamResultScreenState();
}

class _ExamResultScreenState extends State<ExamResultScreen> {
  List<Person> _students = const [];
  Map<String, Map<String, double>> _marks = const {};
  List<StudentResult> _results = const [];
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
      final students = await widget.services.institution.getPeople(groupId: widget.exam.groupId);
      final marks = await widget.services.academic.getMarks(widget.exam.id);
      final scale = await widget.services.gradingScale();
      if (!mounted) return;
      setState(() {
        _students = students;
        _marks = marks;
        _results = computeResults(widget.exam, students.map((s) => s.id), marks, scale: scale);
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

  Future<void> _enterMarks(Person student) async {
    final entered = await showModalBottomSheet<Map<String, double?>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _MarksSheet(
        locale: widget.locale,
        exam: widget.exam,
        student: student,
        current: _marks[student.id] ?? const {},
      ),
    );
    if (entered == null) return;
    await widget.services.academic.saveMarks(widget.exam.id, student.id, entered);
    await _load();
  }

  Future<void> _marksheet(Person student, StudentResult result) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MarksheetScreen(
          services: widget.services,
          locale: widget.locale,
          exam: widget.exam,
          student: student,
          result: result,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final byId = {for (final r in _results) r.personId: r};
    final passed = _results.where((r) => r.passed).length;
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_failed) {
      body = LoadFailure(message: t('list_load_failed'), retryLabel: t('retry'), onRetry: _load);
    } else if (_students.isEmpty) {
      body = EmptyState(icon: Icons.person_off_outlined, title: t('exam_no_students'));
    } else {
      body = ListView(
        padding: const EdgeInsets.all(Space.md),
        children: [
          ResponsiveGrid(
            minTileWidth: 140,
            children: [
              StatTile(icon: Icons.groups_outlined, label: t('exam_examinees'), value: formatCount(_students.length, widget.locale)),
              StatTile(icon: Icons.check_circle_outline, label: t('exam_passed'), value: formatCount(passed, widget.locale)),
              StatTile(icon: Icons.cancel_outlined, label: t('exam_failed'), value: formatCount(_students.length - passed, widget.locale)),
            ],
          ),
          const SizedBox(height: Space.md),
          Text(t('exam_tap_to_enter'), style: Theme.of(context).textTheme.bodySmall),
          for (final student in _students)
            Card(
              child: ListTile(
                title: Text(student.name),
                subtitle: Text(_summary(byId[student.id]!)),
                onTap: () => _enterMarks(student),
                trailing: IconButton(
                  tooltip: t('marksheet'),
                  icon: const Icon(Icons.description_outlined),
                  onPressed: () => _marksheet(student, byId[student.id]!),
                ),
              ),
            ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.exam.name),
        actions: [
          if (_students.isNotEmpty)
            IconButton(
              key: const Key('exam_admit_cards'),
              tooltip: t('admit_cards'),
              icon: const Icon(Icons.badge_outlined),
              onPressed: _admitCards,
            ),
          if (_students.isNotEmpty)
            IconButton(
              key: const Key('exam_result_sheet'),
              tooltip: t('result_sheet'),
              icon: const Icon(Icons.table_chart_outlined),
              onPressed: _resultSheet,
            ),
        ],
      ),
      body: SafeArea(child: body),
    );
  }

  Future<String?> _groupName() async {
    if (widget.exam.groupId == null) return null;
    for (final g in await widget.services.institution.getGroups()) {
      if (g.id == widget.exam.groupId) return g.name;
    }
    return null;
  }

  Future<void> _admitCards() async {
    final groupName = await _groupName();
    if (!mounted) return;
    final students = [..._students]..sort((a, b) => (a.identifier ?? a.name).compareTo(b.identifier ?? b.name));
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => PrintableScreen(
        services: widget.services,
        locale: widget.locale,
        title: t('admit_cards'),
        filename: 'admit_cards',
        pageSize: (_) => const Size(595, double.infinity),
        build: (doc) => AdmitCardsPage(doc: doc, exam: widget.exam, students: students, groupName: groupName),
      ),
    ));
  }

  Future<void> _resultSheet() async {
    String? groupName;
    if (widget.exam.groupId != null) {
      for (final g in await widget.services.institution.getGroups()) {
        if (g.id == widget.exam.groupId) groupName = g.name;
      }
    }
    if (!mounted) return;
    final students = _students;
    final results = _results;
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => PrintableScreen(
        services: widget.services,
        locale: widget.locale,
        title: t('result_sheet'),
        filename: 'result_sheet',
        pageSize: (_) => resultSheetSize,
        build: (doc) => ResultSheetPage(doc: doc, exam: widget.exam, students: students, results: results, groupName: groupName),
      ),
    ));
  }

  String _summary(StudentResult result) {
    final entered = result.subjects.where((s) => s.obtained != null).length;
    if (entered == 0) return t('exam_no_marks_yet');
    final parts = [
      '${t('gpa')} ${formatGpa(result.gpa, widget.locale)}',
      result.overallGrade.letter,
      if (result.position != null) t('merit_position').replaceFirst('{n}', formatCount(result.position!, widget.locale)),
      if (!result.passed) t('result_fail'),
    ];
    return parts.join(' · ');
  }
}

class _MarksSheet extends StatefulWidget {
  const _MarksSheet({required this.locale, required this.exam, required this.student, required this.current});

  final AppLocale locale;
  final Exam exam;
  final Person student;
  final Map<String, double> current;

  @override
  State<_MarksSheet> createState() => _MarksSheetState();
}

class _MarksSheetState extends State<_MarksSheet> {
  late final Map<String, TextEditingController> _fields = {
    for (final s in widget.exam.subjects)
      s.name: TextEditingController(
        text: widget.current[s.name] == null ? '' : formatMark(widget.current[s.name], AppLocale.english),
      ),
  };
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final result = <String, double?>{};
    for (final subject in widget.exam.subjects) {
      final raw = toLatinDigits(_fields[subject.name]!.text.trim());
      if (raw.isEmpty) {
        result[subject.name] = null;
        continue;
      }
      final value = double.tryParse(raw);
      if (value == null || value < 0 || value > subject.fullMarks) {
        setState(() => _error = t('marks_out_of_range').replaceFirst('{subject}', subject.name));
        return;
      }
      result[subject.name] = value;
    }
    Navigator.of(context).pop(result);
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
            Text(widget.student.name, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: Space.md),
            for (final subject in widget.exam.subjects) ...[
              TextField(
                controller: _fields[subject.name],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: subject.name,
                  helperText: t('marks_out_of').replaceFirst('{full}', formatCount(subject.fullMarks, widget.locale)),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: Space.sm),
            ],
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: Space.md),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: _submit,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// One student's marksheet, printable and shareable as a page.
class MarksheetScreen extends StatelessWidget {
  const MarksheetScreen({
    super.key,
    required this.services,
    required this.exam,
    required this.student,
    required this.result,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final Exam exam;
  final Person student;
  final StudentResult result;
  final AppLocale locale;

  String t(String key) => AppText.get(locale, key);

  Future<void> _share(BuildContext context) async {
    String? groupName;
    for (final g in await services.institution.getGroups()) {
      if (g.id == exam.groupId) groupName = g.name;
    }
    if (!context.mounted) return;
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => PrintableScreen(
        services: services,
        locale: locale,
        title: t('marksheet'),
        filename: 'marksheet_${safeFilename(student.identifier ?? student.id)}_${exam.heldOn.year}',
        build: (doc) => MarksheetPage(
          doc: doc,
          exam: exam,
          student: student,
          result: result,
          details: [if (groupName != null) (t('group_student'), groupName)],
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('marksheet')),
        actions: [
          IconButton(tooltip: t('share_print'), icon: const Icon(Icons.ios_share), onPressed: () => _share(context)),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            Text(student.name, style: text.titleLarge),
            Text('${exam.name} · ${formatDate(exam.heldOn, locale)}', style: text.bodySmall),
            const SizedBox(height: Space.md),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: [
                  DataColumn(label: Text(t('routine_subject'))),
                  DataColumn(label: Text(t('marks_obtained')), numeric: true),
                  DataColumn(label: Text(t('letter_grade'))),
                  DataColumn(label: Text(t('grade_point')), numeric: true),
                ],
                rows: [
                  for (final s in result.subjects)
                    DataRow(cells: [
                      DataCell(Text(s.subject.name)),
                      DataCell(Text('${formatMark(s.obtained, locale)} / ${formatCount(s.subject.fullMarks, locale)}')),
                      DataCell(Text(s.grade.letter)),
                      DataCell(Text(formatGpa(s.grade.point, locale))),
                    ]),
                ],
              ),
            ),
            const SizedBox(height: Space.md),
            ResponsiveGrid(
              minTileWidth: 140,
              children: [
                StatTile(icon: Icons.grade_outlined, label: t('gpa'), value: '${formatGpa(result.gpa, locale)} (${result.overallGrade.letter})'),
                StatTile(
                  icon: Icons.functions,
                  label: t('total_marks'),
                  value: '${formatMark(result.total, locale)} / ${formatCount(result.fullTotal, locale)}',
                ),
                StatTile(
                  icon: Icons.emoji_events_outlined,
                  label: t('merit_position_label'),
                  value: result.position == null ? '—' : formatCount(result.position!, locale),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            Text(result.passed ? t('result_pass') : t('result_fail'), style: text.titleMedium),
          ],
        ),
      ),
    );
  }
}
