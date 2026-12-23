import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../application/sale/sale_service.dart';
import '../../domain/models/change_entry.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/models/local_course.dart';
import '../../l10n/app_text.dart';
import '../academic/certificate_screens.dart';
import '../common/ui_kit.dart';
import 'lesson_media.dart';
import 'teaching_screen.dart';

String _newId(String prefix) => '$prefix-${DateTime.now().microsecondsSinceEpoch}';

IconData lessonIcon(LessonKind kind) => switch (kind) {
      LessonKind.text => Icons.article_outlined,
      LessonKind.video => Icons.play_circle_outline,
      LessonKind.file => Icons.attach_file,
      LessonKind.quiz => Icons.quiz_outlined,
    };

/// Who takes a course: the students of its class or fee-based course, or
/// every student when it names neither.
Future<List<Person>> courseLearners(AppServices services, LocalCourse course) async {
  final people = await services.institution.getPeople(groupId: course.groupId, programId: course.programId);
  return people..sort((a, b) => a.name.compareTo(b.name));
}

/// Courses the institution teaches, kept on this phone: lessons with
/// video, reading, files and quizzes; each learner's progress; and a
/// completion certificate.
class LocalCoursesScreen extends StatefulWidget {
  const LocalCoursesScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<LocalCoursesScreen> createState() => _LocalCoursesScreenState();
}

class _LocalCoursesScreenState extends State<LocalCoursesScreen> {
  CourseBook? _book;
  Map<String, int> _learners = const {};
  bool _showArchived = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final book = await widget.services.courses();
    final counts = <String, int>{};
    for (final c in book.courses) {
      counts[c.id] = (await courseLearners(widget.services, c)).length;
    }
    if (!mounted) return;
    setState(() {
      _book = book;
      _learners = counts;
    });
  }

  Future<void> _add() async {
    if (!widget.services.session.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
      return;
    }
    final course = await Navigator.of(context).push<LocalCourse>(MaterialPageRoute<LocalCourse>(
      builder: (_) => CourseFormScreen(services: widget.services, locale: widget.locale),
    ));
    if (course == null || !mounted) return;
    await _load();
    if (!mounted) return;
    await _open(course);
  }

  Future<void> _open(LocalCourse course) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LocalCourseScreen(services: widget.services, courseId: course.id, locale: widget.locale),
    ));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final courses = book == null
        ? const <LocalCourse>[]
        : book.courses.where((c) => c.archived == _showArchived).toList().reversed.toList();
    final active = book?.courses.where((c) => !c.archived).toList() ?? const <LocalCourse>[];
    var finished = 0;
    var enrolled = 0;
    for (final c in active) {
      enrolled += _learners[c.id] ?? 0;
      finished += book!.progress[c.id]?.values.where((p) => p.completed(c)).length ?? 0;
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(t('lms_title')),
        actions: [
          IconButton(
            tooltip: _showArchived ? t('lms_show_active') : t('lms_show_archived'),
            icon: Icon(_showArchived ? Icons.inventory_2 : Icons.inventory_2_outlined),
            onPressed: () => setState(() => _showArchived = !_showArchived),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('lms_add_course'),
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(t('lms_new_course')),
      ),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
                children: [
                  ResponsiveGrid(minTileWidth: 140, children: [
                    StatTile(icon: Icons.school_outlined, label: t('lms_courses'), value: formatCount(active.length, widget.locale)),
                    StatTile(icon: Icons.groups_outlined, label: t('lms_learners'), value: formatCount(enrolled, widget.locale)),
                    StatTile(icon: Icons.workspace_premium_outlined, label: t('lms_completed'), value: formatCount(finished, widget.locale)),
                  ]),
                  SectionHeading(_showArchived ? t('lms_archived_courses') : t('lms_courses')),
                  if (courses.isEmpty)
                    EmptyState(icon: Icons.cast_for_education_outlined, title: t('lms_empty'), message: t('lms_empty_hint')),
                  for (final c in courses)
                    Card(
                      child: ListTile(
                        key: Key('lms_course_${c.id}'),
                        leading: const CircleAvatar(child: Icon(Icons.menu_book_outlined)),
                        title: Text(c.title),
                        subtitle: Text([
                          t('lms_lessons_count').replaceFirst('{count}', formatCount(c.lessons.length, widget.locale)),
                          t('lms_learners_count').replaceFirst('{count}', formatCount(_learners[c.id] ?? 0, widget.locale)),
                          if (c.teacher != null) c.teacher!,
                        ].join(' · ')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(c),
                      ),
                    ),
                  const SizedBox(height: Space.lg),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.public),
                      title: Text(t('lms_online_title')),
                      subtitle: Text(t('lms_online_hint')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => TeachingScreen(services: widget.services, locale: widget.locale),
                      )),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// A course's name, summary, teacher and who takes it.
class CourseFormScreen extends StatefulWidget {
  const CourseFormScreen({super.key, required this.services, this.locale = AppLocale.bangla, this.existing});

  final AppServices services;
  final AppLocale locale;
  final LocalCourse? existing;

  @override
  State<CourseFormScreen> createState() => _CourseFormScreenState();
}

class _CourseFormScreenState extends State<CourseFormScreen> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _summary = TextEditingController(text: widget.existing?.summary ?? '');
  late final _teacher = TextEditingController(text: widget.existing?.teacher ?? '');
  late String _audience = widget.existing?.groupId != null
      ? 'g:${widget.existing!.groupId}'
      : widget.existing?.programId != null
          ? 'p:${widget.existing!.programId}'
          : 'all';
  List<PersonGroup> _groups = const [];
  List<Program> _programs = const [];
  bool _saving = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    () async {
      final groups = await widget.services.institution.getGroups();
      final programs = await widget.services.institution.getPrograms();
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _programs = programs;
      });
    }();
  }

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    _teacher.dispose();
    super.dispose();
  }

  String _audienceName(LocalCourse c) {
    for (final g in _groups) {
      if (g.id == c.groupId) return g.name;
    }
    for (final p in _programs) {
      if (p.id == c.programId) return p.name;
    }
    return t('lms_all_students');
  }

  Map<String, String> _fields(LocalCourse c) => {
        'course_title': c.title,
        'course_summary': c.summary ?? '',
        'lms_teacher': c.teacher ?? '',
        'lms_audience': _audienceName(c),
      };

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty || _saving) return;
    setState(() => _saving = true);
    String? clean(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final groupId = _audience.startsWith('g:') ? _audience.substring(2) : null;
    final programId = _audience.startsWith('p:') ? _audience.substring(2) : null;
    final old = widget.existing;
    final course = old == null
        ? LocalCourse(
            id: _newId('course'),
            title: title,
            createdAt: DateTime.now(),
            summary: clean(_summary),
            teacher: clean(_teacher),
            groupId: groupId,
            programId: programId,
          )
        : old.copyWith(
            title: title,
            summary: () => clean(_summary),
            teacher: () => clean(_teacher),
            groupId: () => groupId,
            programId: () => programId,
          );
    final book = await widget.services.courses();
    await widget.services.saveCourses(book.withCourse(course));
    if (old == null) {
      await widget.services.changes.added('course', course.id, label: course.title, fields: _fields(course));
    } else {
      await widget.services.changes.edited('course', course.id, label: course.title, before: _fields(old), after: _fields(course));
    }
    if (mounted) Navigator.of(context).pop(course);
  }

  @override
  Widget build(BuildContext context) {
    final options = <String>{'all', for (final g in _groups) 'g:${g.id}', for (final p in _programs) 'p:${p.id}'};
    if (!options.contains(_audience)) options.add(_audience);
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? t('lms_new_course') : t('edit_details'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            TextField(
              key: const Key('lms_course_title'),
              controller: _title,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: '${t('course_title')} *', border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _summary,
              maxLines: 3,
              decoration: InputDecoration(labelText: t('course_summary'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _teacher,
              decoration: InputDecoration(labelText: t('lms_teacher'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            DropdownButtonFormField<String>(
              initialValue: _audience,
              isExpanded: true,
              decoration: InputDecoration(labelText: t('lms_audience'), border: const OutlineInputBorder()),
              items: [
                for (final o in options)
                  DropdownMenuItem(
                    value: o,
                    child: Text(o == 'all'
                        ? t('lms_all_students')
                        : o.startsWith('g:')
                            ? (_groups.where((g) => 'g:${g.id}' == o).firstOrNull?.name ?? o)
                            : (_programs.where((p) => 'p:${p.id}' == o).firstOrNull?.name ?? o)),
                  ),
              ],
              onChanged: (v) => setState(() => _audience = v ?? 'all'),
            ),
            const SizedBox(height: Space.lg),
            FilledButton(
              key: const Key('lms_course_save'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: _title.text.trim().isEmpty || _saving ? null : _save,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// One course: its lessons in order, and its learners with progress.
class LocalCourseScreen extends StatefulWidget {
  const LocalCourseScreen({super.key, required this.services, required this.courseId, this.locale = AppLocale.bangla});

  final AppServices services;
  final String courseId;
  final AppLocale locale;

  @override
  State<LocalCourseScreen> createState() => _LocalCourseScreenState();
}

class _LocalCourseScreenState extends State<LocalCourseScreen> {
  CourseBook? _book;
  List<Person> _learners = const [];

  String t(String key) => AppText.get(widget.locale, key);

  LocalCourse? get _course => _book?.courses.where((c) => c.id == widget.courseId).firstOrNull;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final book = await widget.services.courses();
    final course = book.courses.where((c) => c.id == widget.courseId).firstOrNull;
    final learners = course == null ? const <Person>[] : await courseLearners(widget.services, course);
    if (!mounted) return;
    setState(() {
      _book = book;
      _learners = learners;
    });
  }

  bool _guard() {
    if (widget.services.session.canEdit) return true;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('staff_cannot_edit'))));
    return false;
  }

  Future<void> _saveLessons(LocalCourse course, List<CourseLesson> lessons) async {
    final book = await widget.services.courses();
    await widget.services.saveCourses(book.withCourse(course.copyWith(lessons: lessons)));
    await _load();
  }

  Future<void> _editLesson(LocalCourse course, [CourseLesson? lesson]) async {
    if (!_guard()) return;
    final saved = await Navigator.of(context).push<CourseLesson>(MaterialPageRoute<CourseLesson>(
      builder: (_) => LessonFormScreen(locale: widget.locale, existing: lesson),
    ));
    if (saved == null) return;
    final lessons = [...course.lessons];
    final i = lessons.indexWhere((l) => l.id == saved.id);
    if (i < 0) {
      lessons.add(saved);
      await widget.services.changes.added('lesson', saved.id, label: '${course.title}: ${saved.title}');
    } else {
      lessons[i] = saved;
      await widget.services.changes.edited('lesson', saved.id,
          label: '${course.title}: ${saved.title}',
          before: {'course_title': lesson!.title, 'lms_lesson_kind': t('lms_kind_${lesson.kind.name}')},
          after: {'course_title': saved.title, 'lms_lesson_kind': t('lms_kind_${saved.kind.name}')});
    }
    await _saveLessons(course, lessons);
  }

  Future<void> _removeLesson(LocalCourse course, CourseLesson lesson) async {
    if (!_guard()) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('lms_remove_lesson')),
        content: Text(lesson.title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('lms_remove'))),
        ],
      ),
    );
    if (ok != true) return;
    await widget.services.changes.action('lesson', lesson.id, ChangeAction.removed, label: '${course.title}: ${lesson.title}');
    await _saveLessons(course, course.lessons.where((l) => l.id != lesson.id).toList());
  }

  Future<void> _editCourse(LocalCourse course) async {
    if (!_guard()) return;
    await Navigator.of(context).push<LocalCourse>(MaterialPageRoute<LocalCourse>(
      builder: (_) => CourseFormScreen(services: widget.services, locale: widget.locale, existing: course),
    ));
    await _load();
  }

  Future<void> _archive(LocalCourse course) async {
    if (!_guard()) return;
    final book = await widget.services.courses();
    await widget.services.saveCourses(book.withCourse(course.copyWith(archived: !course.archived)));
    await widget.services.changes
        .action('course', course.id, course.archived ? ChangeAction.restored : ChangeAction.archived, label: course.title);
    await _load();
  }

  Future<void> _openLesson(LocalCourse course, CourseLesson lesson) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LessonViewScreen(services: widget.services, course: course, lesson: lesson, locale: widget.locale),
    ));
    await _load();
  }

  Future<void> _openLearner(LocalCourse course, Person person) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LearnerProgressScreen(services: widget.services, courseId: course.id, person: person, locale: widget.locale),
    ));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final course = _course;
    final book = _book;
    if (book == null || course == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    final text = Theme.of(context).textTheme;
    final completed = _learners.where((p) => book.of(course.id, p.id).completed(course)).length;
    final average = _learners.isEmpty
        ? 0
        : (_learners.fold<int>(0, (s, p) => s + book.of(course.id, p.id).percent(course)) / _learners.length).round();
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(course.title),
          actions: [
            PopupMenuButton<String>(
              key: const Key('lms_course_menu'),
              onSelected: (v) => v == 'edit' ? _editCourse(course) : _archive(course),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'edit', child: Text(t('edit_details'))),
                PopupMenuItem(value: 'archive', child: Text(course.archived ? t('lms_restore') : t('lms_archive'))),
              ],
            ),
          ],
          bottom: TabBar(tabs: [
            Tab(text: t('lms_tab_lessons')),
            Tab(text: t('lms_tab_learners')),
          ]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          key: const Key('lms_add_lesson'),
          onPressed: () => _editLesson(course),
          icon: const Icon(Icons.add),
          label: Text(t('lms_add_lesson')),
        ),
        body: SafeArea(
          child: TabBarView(children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
              children: [
                if (course.summary != null) Text(course.summary!, style: text.bodyMedium),
                const SizedBox(height: Space.sm),
                ResponsiveGrid(minTileWidth: 140, children: [
                  StatTile(icon: Icons.list_alt, label: t('lms_tab_lessons'), value: formatCount(course.lessons.length, widget.locale),
                      caption: course.minutes == 0 ? null : t('lms_minutes').replaceFirst('{count}', formatCount(course.minutes, widget.locale))),
                  StatTile(icon: Icons.trending_up, label: t('lms_average'), value: '${formatCount(average, widget.locale)}%'),
                ]),
                if (course.lessons.isEmpty) EmptyState(icon: Icons.playlist_add, title: t('lms_no_lessons'), message: t('lms_no_lessons_hint')),
                if (course.lessons.isNotEmpty) ...[
                  const SizedBox(height: Space.sm),
                  Text(t('lms_reorder_hint'), style: text.bodySmall),
                  ReorderableListView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    onReorderItem: (from, to) {
                      if (!_guard()) return;
                      final lessons = [...course.lessons];
                      lessons.insert(to, lessons.removeAt(from));
                      _saveLessons(course, lessons);
                    },
                    children: [
                      for (final (i, lesson) in course.lessons.indexed)
                        Card(
                          key: ValueKey(lesson.id),
                          child: ListTile(
                            leading: ReorderableDragStartListener(
                              index: i,
                              child: CircleAvatar(child: Text(formatCount(i + 1, widget.locale))),
                            ),
                            title: Text(lesson.title),
                            subtitle: Text([
                              t('lms_kind_${lesson.kind.name}'),
                              if (lesson.minutes != null) t('lms_minutes').replaceFirst('{count}', formatCount(lesson.minutes!, widget.locale)),
                              if (lesson.kind == LessonKind.quiz)
                                t('lms_questions_count').replaceFirst('{count}', formatCount(lesson.questions.length, widget.locale)),
                            ].join(' · ')),
                            onTap: () => _openLesson(course, lesson),
                            trailing: PopupMenuButton<String>(
                              onSelected: (v) => v == 'edit' ? _editLesson(course, lesson) : _removeLesson(course, lesson),
                              itemBuilder: (_) => [
                                PopupMenuItem(value: 'edit', child: Text(t('edit_details'))),
                                PopupMenuItem(value: 'remove', child: Text(t('lms_remove'))),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
            ListView(
              padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
              children: [
                ResponsiveGrid(minTileWidth: 140, children: [
                  StatTile(icon: Icons.groups_outlined, label: t('lms_learners'), value: formatCount(_learners.length, widget.locale)),
                  StatTile(icon: Icons.workspace_premium_outlined, label: t('lms_completed'), value: formatCount(completed, widget.locale)),
                ]),
                const SizedBox(height: Space.sm),
                if (_learners.isEmpty) EmptyState(icon: Icons.person_off_outlined, title: t('lms_no_learners'), message: t('lms_no_learners_hint')),
                for (final p in _learners)
                  Card(
                    child: ListTile(
                      key: Key('lms_learner_${p.id}'),
                      title: Text(p.name),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: Space.xs),
                        child: LinearProgressIndicator(value: book.of(course.id, p.id).percent(course) / 100),
                      ),
                      trailing: book.of(course.id, p.id).completed(course)
                          ? const Icon(Icons.workspace_premium, color: Colors.amber)
                          : Text('${formatCount(book.of(course.id, p.id).percent(course), widget.locale)}%'),
                      onTap: () => _openLearner(course, p),
                    ),
                  ),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}

/// One learner in one course: tick lessons as finished, take quizzes on
/// this phone, and issue the completion certificate at the end.
class LearnerProgressScreen extends StatefulWidget {
  const LearnerProgressScreen({
    super.key,
    required this.services,
    required this.courseId,
    required this.person,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final String courseId;
  final Person person;
  final AppLocale locale;

  @override
  State<LearnerProgressScreen> createState() => _LearnerProgressScreenState();
}

class _LearnerProgressScreenState extends State<LearnerProgressScreen> {
  CourseBook? _book;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final book = await widget.services.courses();
    if (mounted) setState(() => _book = book);
  }

  Future<void> _toggle(LocalCourse course, CourseLesson lesson, bool done) async {
    final book = await widget.services.courses();
    await widget.services.saveCourses(book.markDone(course.id, widget.person.id, lesson.id, done));
    await widget.services.changes.edited('course_progress', '${course.id}:${widget.person.id}',
        label: '${widget.person.name}: ${course.title}',
        before: {'lms_lesson_status': '${lesson.title}: ${done ? t('lms_not_done') : t('lms_done')}'},
        after: {'lms_lesson_status': '${lesson.title}: ${done ? t('lms_done') : t('lms_not_done')}'});
    await _load();
  }

  Future<void> _quiz(LocalCourse course, CourseLesson lesson) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => QuizScreen(services: widget.services, course: course, lesson: lesson, person: widget.person, locale: widget.locale),
    ));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final course = book?.courses.where((c) => c.id == widget.courseId).firstOrNull;
    if (book == null || course == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    final progress = book.of(course.id, widget.person.id);
    final percent = progress.percent(course);
    return Scaffold(
      appBar: AppBar(title: Text(widget.person.name)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            ResponsiveGrid(minTileWidth: 140, children: [
              StatTile(
                icon: Icons.trending_up,
                label: course.title,
                value: '${formatCount(percent, widget.locale)}%',
                caption: progress.lastAt == null ? t('lms_not_started') : formatDate(progress.lastAt!, widget.locale),
              ),
            ]),
            const SizedBox(height: Space.sm),
            for (final lesson in course.lessons)
              Card(
                child: lesson.kind == LessonKind.quiz
                    ? ListTile(
                        leading: Icon(progress.done.contains(lesson.id) ? Icons.check_circle : lessonIcon(lesson.kind),
                            color: progress.done.contains(lesson.id) ? Colors.green : null),
                        title: Text(lesson.title),
                        subtitle: Text(progress.quizScores[lesson.id] == null
                            ? t('lms_quiz_not_taken')
                            : t('lms_quiz_best').replaceFirst('{score}', formatCount(progress.quizScores[lesson.id]!, widget.locale))),
                        trailing: FilledButton.tonal(
                          key: Key('lms_take_quiz_${lesson.id}'),
                          onPressed: lesson.questions.isEmpty ? null : () => _quiz(course, lesson),
                          child: Text(t('lms_take_quiz')),
                        ),
                      )
                    : CheckboxListTile(
                        key: Key('lms_done_${lesson.id}'),
                        value: progress.done.contains(lesson.id),
                        secondary: Icon(lessonIcon(lesson.kind)),
                        title: Text(lesson.title),
                        subtitle: Text(t('lms_kind_${lesson.kind.name}')),
                        onChanged: (v) => _toggle(course, lesson, v ?? false),
                      ),
              ),
            const SizedBox(height: Space.lg),
            FilledButton.icon(
              key: const Key('lms_certificate'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: progress.completed(course)
                  ? () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => IssueCertificateScreen(services: widget.services, locale: widget.locale, personId: widget.person.id),
                      ))
                  : null,
              icon: const Icon(Icons.workspace_premium_outlined),
              label: Text(t('lms_issue_certificate')),
            ),
            if (!progress.completed(course))
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: Text(t('lms_certificate_hint'), style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
              ),
          ],
        ),
      ),
    );
  }
}

/// A lesson as learners see it.
class LessonViewScreen extends StatelessWidget {
  const LessonViewScreen({
    super.key,
    required this.services,
    required this.course,
    required this.lesson,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final LocalCourse course;
  final CourseLesson lesson;
  final AppLocale locale;

  @override
  Widget build(BuildContext context) {
    String t(String key) => AppText.get(locale, key);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(lesson.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            Text(course.title, style: text.labelLarge),
            const SizedBox(height: Space.sm),
            if (lesson.kind == LessonKind.video && lesson.url != null) LessonVideo(url: lesson.url!, locale: locale),
            if (lesson.kind == LessonKind.file && lesson.url != null)
              LessonLinkCard(url: lesson.url!, locale: locale, icon: Icons.attach_file, titleKey: 'lms_kind_file', actionKey: 'lms_open_file'),
            if (lesson.body != null) ...[
              const SizedBox(height: Space.md),
              SelectableText(lesson.body!, style: text.bodyLarge),
            ],
            if (lesson.kind == LessonKind.quiz) ...[
              Text(t('lms_questions_count').replaceFirst('{count}', formatCount(lesson.questions.length, locale)), style: text.titleMedium),
              const SizedBox(height: Space.sm),
              for (final (i, q) in lesson.questions.indexed)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(Space.md),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${formatCount(i + 1, locale)}. ${q.question}', style: text.titleSmall),
                      for (final (j, o) in q.options.indexed)
                        Padding(
                          padding: const EdgeInsets.only(top: Space.xs),
                          child: Row(children: [
                            Icon(j == q.answer ? Icons.check_circle : Icons.radio_button_unchecked, size: 18,
                                color: j == q.answer ? Colors.green : null),
                            const SizedBox(width: Space.xs),
                            Expanded(child: Text(o)),
                          ]),
                        ),
                    ]),
                  ),
                ),
              Text(t('lms_quiz_teacher_view'), style: text.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

/// A learner answers a quiz on this phone; the score is saved, and a pass
/// finishes the lesson.
class QuizScreen extends StatefulWidget {
  const QuizScreen({
    super.key,
    required this.services,
    required this.course,
    required this.lesson,
    required this.person,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final LocalCourse course;
  final CourseLesson lesson;
  final Person person;
  final AppLocale locale;

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  late final List<int?> _chosen = List.filled(widget.lesson.questions.length, null);
  int? _score;

  String t(String key) => AppText.get(widget.locale, key);

  Future<void> _submit() async {
    final score = quizScore(widget.lesson.questions, _chosen);
    final book = await widget.services.courses();
    await widget.services.saveCourses(book.recordQuiz(widget.course.id, widget.person.id, widget.lesson, score));
    await widget.services.changes.added('quiz_attempt', '${widget.lesson.id}:${widget.person.id}',
        label: '${widget.person.name}: ${widget.lesson.title}', fields: {'lms_score': '$score%'});
    if (mounted) setState(() => _score = score);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final score = _score;
    final passed = score != null && score >= widget.lesson.passPercent;
    return Scaffold(
      appBar: AppBar(title: Text(widget.lesson.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            Text(widget.person.name, style: text.labelLarge),
            Text(t('lms_pass_mark').replaceFirst('{count}', formatCount(widget.lesson.passPercent, widget.locale)), style: text.bodySmall),
            if (score != null)
              Card(
                color: passed ? Colors.green.withValues(alpha: 0.12) : Theme.of(context).colorScheme.errorContainer,
                child: ListTile(
                  leading: Icon(passed ? Icons.emoji_events_outlined : Icons.refresh),
                  title: Text(t('lms_score_is').replaceFirst('{score}', formatCount(score, widget.locale))),
                  subtitle: Text(passed ? t('lms_quiz_passed') : t('lms_quiz_failed')),
                ),
              ),
            for (final (i, q) in widget.lesson.questions.indexed)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(Space.sm),
                  child: RadioGroup<int>(
                    groupValue: _chosen[i],
                    onChanged: (v) {
                      if (score == null) setState(() => _chosen[i] = v);
                    },
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(
                        padding: const EdgeInsets.all(Space.xs),
                        child: Text('${formatCount(i + 1, widget.locale)}. ${q.question}', style: text.titleSmall),
                      ),
                      for (final (j, o) in q.options.indexed)
                        RadioListTile<int>(
                          key: Key('lms_q${i}_o$j'),
                          value: j,
                          dense: true,
                          title: Text(o),
                          secondary: score == null
                              ? null
                              : Icon(j == q.answer ? Icons.check : (_chosen[i] == j ? Icons.close : null),
                                  color: j == q.answer ? Colors.green : Colors.red),
                        ),
                    ]),
                  ),
                ),
              ),
            const SizedBox(height: Space.md),
            if (score == null)
              FilledButton(
                key: const Key('lms_quiz_submit'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                onPressed: _chosen.contains(null) ? null : _submit,
                child: Text(t('lms_quiz_submit')),
              )
            else
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                onPressed: () => setState(() {
                  _score = null;
                  _chosen.fillRange(0, _chosen.length, null);
                }),
                child: Text(t('lms_quiz_again')),
              ),
          ],
        ),
      ),
    );
  }
}

class _QuestionBoxes {
  _QuestionBoxes([QuizQuestion? q])
      : question = TextEditingController(text: q?.question ?? ''),
        options = [for (final o in q?.options ?? const ['', '', '', '']) TextEditingController(text: o)],
        answer = q?.answer ?? 0;

  final TextEditingController question;
  final List<TextEditingController> options;
  int answer;

  QuizQuestion get value => QuizQuestion(
        question: question.text.trim(),
        options: [for (final o in options) if (o.text.trim().isNotEmpty) o.text.trim()],
        answer: () {
          var index = 0;
          for (var i = 0; i < options.length; i++) {
            if (i == answer) return index;
            if (options[i].text.trim().isNotEmpty) index++;
          }
          return -1;
        }(),
      );

  void dispose() {
    question.dispose();
    for (final o in options) {
      o.dispose();
    }
  }
}

/// Adds or changes a lesson: reading, video, file or quiz.
class LessonFormScreen extends StatefulWidget {
  const LessonFormScreen({super.key, this.locale = AppLocale.bangla, this.existing});

  final AppLocale locale;
  final CourseLesson? existing;

  @override
  State<LessonFormScreen> createState() => _LessonFormScreenState();
}

class _LessonFormScreenState extends State<LessonFormScreen> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _body = TextEditingController(text: widget.existing?.body ?? '');
  late final _url = TextEditingController(text: widget.existing?.url ?? '');
  late final _minutes = TextEditingController(text: widget.existing?.minutes == null ? '' : '${widget.existing!.minutes}');
  late final _pass = TextEditingController(text: '${widget.existing?.passPercent ?? 60}');
  late LessonKind _kind = widget.existing?.kind ?? LessonKind.text;
  late final List<_QuestionBoxes> _questions = [for (final q in widget.existing?.questions ?? const <QuizQuestion>[]) _QuestionBoxes(q)];
  String? _error;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    for (final c in [_title, _body, _url, _minutes, _pass]) {
      c.dispose();
    }
    for (final q in _questions) {
      q.dispose();
    }
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = t('lms_lesson_title_needed'));
      return;
    }
    final url = _url.text.trim();
    if ((_kind == LessonKind.video || _kind == LessonKind.file)) {
      final uri = Uri.tryParse(url);
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
        setState(() => _error = t('lms_link_invalid'));
        return;
      }
    }
    final minutesText = toLatinDigits(_minutes.text.trim());
    final minutes = minutesText.isEmpty ? null : int.tryParse(minutesText);
    if (minutesText.isNotEmpty && (minutes == null || minutes <= 0)) {
      setState(() => _error = t('whole_number_invalid'));
      return;
    }
    final questions = <QuizQuestion>[];
    var pass = 60;
    if (_kind == LessonKind.quiz) {
      for (final q in _questions) {
        final v = q.value;
        if (!v.valid) {
          setState(() => _error = t('lms_question_invalid'));
          return;
        }
        questions.add(v);
      }
      if (questions.isEmpty) {
        setState(() => _error = t('lms_quiz_needs_question'));
        return;
      }
      final p = int.tryParse(toLatinDigits(_pass.text.trim()));
      if (p == null || p < 1 || p > 100) {
        setState(() => _error = t('lms_pass_invalid'));
        return;
      }
      pass = p;
    }
    Navigator.of(context).pop(CourseLesson(
      id: widget.existing?.id ?? _newId('lesson'),
      title: title,
      kind: _kind,
      body: _body.text.trim().isEmpty ? null : _body.text.trim(),
      url: _kind == LessonKind.video || _kind == LessonKind.file ? url : null,
      minutes: minutes,
      questions: questions,
      passPercent: pass,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? t('lms_add_lesson') : t('edit_details'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            SegmentedButton<LessonKind>(
              segments: [
                for (final k in LessonKind.values)
                  ButtonSegment(value: k, icon: Icon(lessonIcon(k)), label: Text(t('lms_kind_${k.name}'))),
              ],
              selected: {_kind},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
            const SizedBox(height: Space.md),
            TextField(
              key: const Key('lms_lesson_title'),
              controller: _title,
              decoration: InputDecoration(labelText: '${t('lms_lesson_title')} *', border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            if (_kind == LessonKind.video || _kind == LessonKind.file) ...[
              TextField(
                key: const Key('lms_lesson_url'),
                controller: _url,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: _kind == LessonKind.video ? t('lms_video_link') : t('lms_file_link'),
                  helperText: _kind == LessonKind.video ? t('lms_video_hint') : t('lms_file_hint'),
                  helperMaxLines: 2,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: Space.md),
            ],
            TextField(
              controller: _minutes,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: t('lms_lesson_minutes'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            TextField(
              key: const Key('lms_lesson_body'),
              controller: _body,
              minLines: _kind == LessonKind.text ? 6 : 2,
              maxLines: 20,
              decoration: InputDecoration(
                labelText: _kind == LessonKind.text ? t('lms_lesson_text') : t('lms_lesson_notes'),
                alignLabelWithHint: true,
                border: const OutlineInputBorder(),
              ),
            ),
            if (_kind == LessonKind.quiz) ...[
              const SizedBox(height: Space.md),
              TextField(
                controller: _pass,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: t('lms_pass_percent'), border: const OutlineInputBorder()),
              ),
              SectionHeading(
                t('lms_questions'),
                action: TextButton.icon(
                  key: const Key('lms_add_question'),
                  onPressed: () => setState(() => _questions.add(_QuestionBoxes())),
                  icon: const Icon(Icons.add),
                  label: Text(t('lms_add_question')),
                ),
              ),
              for (final (i, q) in _questions.indexed)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(Space.sm),
                    child: RadioGroup<int>(
                      groupValue: q.answer,
                      onChanged: (v) => setState(() => q.answer = v ?? 0),
                      child: Column(children: [
                        Row(children: [
                          Expanded(
                            child: TextField(
                              key: Key('lms_question_$i'),
                              controller: q.question,
                              decoration: InputDecoration(labelText: '${t('lms_question')} ${formatCount(i + 1, widget.locale)}'),
                            ),
                          ),
                          IconButton(
                            tooltip: t('lms_remove'),
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => setState(() => _questions.removeAt(i).dispose()),
                          ),
                        ]),
                        for (final (j, o) in q.options.indexed)
                          Row(children: [
                            Radio<int>(key: Key('lms_answer_${i}_$j'), value: j),
                            Expanded(
                              child: TextField(
                                key: Key('lms_option_${i}_$j'),
                                controller: o,
                                decoration: InputDecoration(labelText: '${t('lms_option')} ${formatCount(j + 1, widget.locale)}', isDense: true),
                              ),
                            ),
                          ]),
                        Align(alignment: AlignmentDirectional.centerStart, child: Text(t('lms_answer_hint'), style: Theme.of(context).textTheme.bodySmall)),
                      ]),
                    ),
                  ),
                ),
            ],
            if (_error != null) ...[
              const SizedBox(height: Space.sm),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: Space.lg),
            FilledButton(
              key: const Key('lms_lesson_save'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: _save,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}
