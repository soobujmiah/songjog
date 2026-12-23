import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../data/remote/lms_api.dart';
import '../../l10n/app_text.dart';
import '../auth/sign_in_screen.dart';
import '../common/ui_kit.dart';
import 'course_catalog_screen.dart';

/// Courses the signed-in user teaches: create, add lessons, publish.
class TeachingScreen extends StatefulWidget {
  const TeachingScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<TeachingScreen> createState() => _TeachingScreenState();
}

class _TeachingScreenState extends State<TeachingScreen> {
  late Future<List<CourseInfo>> _courses;

  String t(String key) => AppText.get(widget.locale, key);
  LmsApi get _lms => LmsApi(widget.services.api, widget.services.auth);

  @override
  void initState() {
    super.initState();
    _courses = _lms.teaching();
  }

  void _reload() => setState(() { _courses = _lms.teaching(); });

  Future<void> _create() async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _NewCourseDialog(locale: widget.locale),
    );
    if (result == null) return;
    final (titleText, summaryText) = result;
    final created = titleText.isNotEmpty;
    if (!created) return;
    try {
      final course = await _lms.createCourse(title: titleText, summary: summaryText);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => CourseEditorScreen(services: widget.services, courseId: course.id, locale: widget.locale),
      ));
      _reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(apiFailureText(e, widget.locale))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('teaching'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: Text(t('new_online_course')),
      ),
      body: SafeArea(
        child: FutureBuilder<List<CourseInfo>>(
          future: _courses,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return LoadFailure(
                message: apiFailureText(snapshot.error!, widget.locale),
                retryLabel: t('retry'),
                onRetry: _reload,
              );
            }
            final courses = snapshot.data!;
            if (courses.isEmpty) {
              return EmptyState(icon: Icons.cast_for_education_outlined, title: t('no_teaching_courses'));
            }
            return ListView.separated(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: courses.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) => CourseTile(
                course: courses[index],
                locale: widget.locale,
                onTap: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => CourseEditorScreen(
                      services: widget.services,
                      courseId: courses[index].id,
                      locale: widget.locale,
                    ),
                  ));
                  _reload();
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Owner view of one course: lessons in order, add a lesson, publish.
class CourseEditorScreen extends StatefulWidget {
  const CourseEditorScreen({
    super.key,
    required this.services,
    required this.courseId,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final String courseId;
  final AppLocale locale;

  @override
  State<CourseEditorScreen> createState() => _CourseEditorScreenState();
}

class _CourseEditorScreenState extends State<CourseEditorScreen> {
  late Future<CourseInfo> _course;
  bool _busy = false;

  String t(String key) => AppText.get(widget.locale, key);
  LmsApi get _lms => LmsApi(widget.services.api, widget.services.auth);

  @override
  void initState() {
    super.initState();
    _course = _lms.course(widget.courseId);
  }

  void _reload() => setState(() { _course = _lms.course(widget.courseId); });

  Future<void> _run(Future<void> Function() action, String doneKey) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t(doneKey))));
      _reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(apiFailureText(e, widget.locale))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addLesson() async {
    final result = await showModalBottomSheet<_LessonDraft>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _LessonForm(locale: widget.locale),
    );
    if (result == null) return;
    await _run(
      () => _lms.addLesson(
        widget.courseId,
        title: result.title,
        kind: result.kind,
        body: result.body,
        videoUrl: result.videoUrl,
        resourceUrl: result.resourceUrl,
        isPreview: result.isPreview,
      ),
      'lesson_added',
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<CourseInfo>(
      future: _course,
      builder: (context, snapshot) {
        final course = snapshot.data;
        return Scaffold(
          appBar: AppBar(title: Text(course?.title ?? t('course'))),
          floatingActionButton: course == null || course.status == 'archived'
              ? null
              : FloatingActionButton.extended(
                  onPressed: _busy ? null : _addLesson,
                  icon: const Icon(Icons.add),
                  label: Text(t('add_lesson')),
                ),
          body: SafeArea(
            child: snapshot.connectionState != ConnectionState.done
                ? const Center(child: CircularProgressIndicator())
                : snapshot.hasError
                    ? LoadFailure(
                        message: apiFailureText(snapshot.error!, widget.locale),
                        retryLabel: t('retry'),
                        onRetry: _reload,
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 96),
                        children: [
                          Text(t('course_status_${course!.status}'), style: Theme.of(context).textTheme.labelLarge),
                          const SizedBox(height: Space.sm),
                          if (course.status == 'draft')
                            FilledButton.icon(
                              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                              onPressed: _busy || course.lessons.isEmpty
                                  ? null
                                  : () => _run(() async => _lms.publish(widget.courseId), 'course_published'),
                              icon: const Icon(Icons.public),
                              label: Text(course.lessons.isEmpty ? t('publish_needs_lesson') : t('publish_course')),
                            ),
                          const SizedBox(height: Space.md),
                          Text(t('lessons'), style: Theme.of(context).textTheme.titleMedium),
                          if (course.lessons.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: Space.md),
                              child: Text(t('no_lessons_yet')),
                            ),
                          for (final lesson in course.lessons)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(lesson.kind == 'video' ? Icons.play_circle_outline : Icons.article_outlined),
                              title: Text('${formatCount(lesson.position, widget.locale)}. ${lesson.title}'),
                              subtitle: lesson.isPreview ? Text(t('preview_lesson')) : null,
                            ),
                        ],
                      ),
          ),
        );
      },
    );
  }
}

class _LessonDraft {
  const _LessonDraft(this.title, this.kind, this.body, this.videoUrl, this.resourceUrl, this.isPreview);

  final String title;
  final String kind;
  final String? body;
  final String? videoUrl;
  final String? resourceUrl;
  final bool isPreview;
}

class _LessonForm extends StatefulWidget {
  const _LessonForm({required this.locale});

  final AppLocale locale;

  @override
  State<_LessonForm> createState() => _LessonFormState();
}

class _LessonFormState extends State<_LessonForm> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _url = TextEditingController();
  final _resource = TextEditingController();
  String _kind = 'text';
  bool _preview = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _body, _url, _resource]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _url.dispose();
    _resource.dispose();
    super.dispose();
  }

  bool get _resourceValid {
    final value = _resource.text.trim();
    return value.isEmpty || value.startsWith('https://');
  }

  bool get _valid =>
      _title.text.trim().isNotEmpty &&
      _resourceValid &&
      (_kind == 'text' ? _body.text.trim().isNotEmpty : _url.text.trim().startsWith('https://'));

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: Space.md,
        right: Space.md,
        bottom: MediaQuery.viewInsetsOf(context).bottom + Space.md,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t('add_lesson'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: Space.md),
            TextField(
              controller: _title,
              decoration: InputDecoration(labelText: t('lesson_title'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: Space.md),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'text', label: Text(t('lesson_kind_text')), icon: const Icon(Icons.article_outlined)),
                ButtonSegment(value: 'video', label: Text(t('lesson_kind_video')), icon: const Icon(Icons.play_circle_outline)),
              ],
              selected: {_kind},
              onSelectionChanged: (value) => setState(() => _kind = value.first),
            ),
            const SizedBox(height: Space.md),
            if (_kind == 'text')
              TextField(
                controller: _body,
                minLines: 4,
                maxLines: 12,
                decoration: InputDecoration(labelText: t('lesson_body'), border: const OutlineInputBorder()),
              )
            else
              TextField(
                controller: _url,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: t('lesson_video_url'),
                  helperText: t('lesson_video_url_hint'),
                  border: const OutlineInputBorder(),
                ),
              ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _resource,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: t('lesson_resource_url'),
                helperText: t('lesson_resource_url_hint'),
                errorText: _resourceValid ? null : t('lesson_resource_url_invalid'),
                border: const OutlineInputBorder(),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _preview,
              onChanged: (value) => setState(() => _preview = value),
              title: Text(t('lesson_is_preview')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
              onPressed: _valid
                  ? () => Navigator.of(context).pop(_LessonDraft(
                        _title.text.trim(),
                        _kind,
                        _kind == 'text' ? _body.text.trim() : null,
                        _kind == 'video' ? _url.text.trim() : null,
                        _resource.text.trim().isEmpty ? null : _resource.text.trim(),
                        _preview,
                      ))
                  : null,
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for a new course's title and summary. Owns its text boxes, so they
/// live until the dialog has fully closed.
class _NewCourseDialog extends StatefulWidget {
  const _NewCourseDialog({required this.locale});

  final AppLocale locale;

  @override
  State<_NewCourseDialog> createState() => _NewCourseDialogState();
}

class _NewCourseDialogState extends State<_NewCourseDialog> {
  final _title = TextEditingController();
  final _summary = TextEditingController();

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(t('new_online_course')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _title, autofocus: true, decoration: InputDecoration(labelText: t('course_title'))),
            TextField(controller: _summary, maxLines: 3, decoration: InputDecoration(labelText: t('course_summary'))),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(
            onPressed: () => Navigator.pop(context, (_title.text.trim(), _summary.text.trim())),
            child: Text(t('save')),
          ),
        ],
      );
}
