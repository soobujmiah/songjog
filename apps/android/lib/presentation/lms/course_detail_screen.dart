import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_services.dart';
import '../../data/remote/lms_api.dart';
import '../../l10n/app_text.dart';
import '../auth/sign_in_screen.dart';
import '../common/ui_kit.dart';

/// Course outline, enrollment and progress. Lesson content opens only for
/// previews, enrolled learners and the course owner (checked by the server).
class CourseDetailScreen extends StatefulWidget {
  const CourseDetailScreen({
    super.key,
    required this.services,
    required this.courseId,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final String courseId;
  final AppLocale locale;

  @override
  State<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends State<CourseDetailScreen> {
  CourseInfo? _course;
  CourseProgress? _progress;
  Object? _error;
  bool _loading = true;
  bool _busy = false;

  String t(String key) => AppText.get(widget.locale, key);
  LmsApi get _lms => LmsApi(widget.services.api, widget.services.auth);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final course = await _lms.course(widget.courseId);
      final progress = await _lms.progress(widget.courseId);
      if (!mounted) return;
      setState(() {
        _course = course;
        _progress = progress;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  Future<bool> _ensureSignedIn() async {
    if (widget.services.auth.isSignedIn) return true;
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => SignInScreen(services: widget.services, locale: widget.locale)),
    );
    return ok == true;
  }

  Future<void> _enroll() async {
    if (!await _ensureSignedIn() || !mounted) return;
    setState(() => _busy = true);
    try {
      final outcome = await _lms.enroll(widget.courseId);
      if (!mounted) return;
      final message = switch (outcome) {
        EnrollOutcome.enrolled => t('enrolled'),
        EnrollOutcome.alreadyEnrolled => t('already_enrolled'),
        EnrollOutcome.paymentRequired => t('payment_not_available'),
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(apiFailureText(e, widget.locale))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openLesson(LessonInfo lesson) async {
    if (!await _ensureSignedIn() || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LessonScreen(
        services: widget.services,
        courseId: widget.courseId,
        lessonId: lesson.id,
        enrolled: _progress != null,
        locale: widget.locale,
      ),
    ));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_course?.title ?? t('course'))),
      body: SafeArea(child: _body()),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return LoadFailure(message: apiFailureText(_error!, widget.locale), retryLabel: t('retry'), onRetry: _load);
    }
    final course = _course!;
    final progress = _progress;
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(Space.md),
      children: [
        Text(course.title, style: text.headlineSmall),
        if (course.summary != null) ...[
          const SizedBox(height: Space.sm),
          Text(course.summary!),
        ],
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          children: [
            Chip(label: Text(course.isFree ? t('free') : formatMoney(course.pricePoisha, widget.locale))),
            Chip(label: Text(t('lesson_count').replaceFirst('{count}', formatCount(course.lessons.length, widget.locale)))),
            if (course.category != null) Chip(label: Text(course.category!)),
            if (!course.isPublished) Chip(label: Text(t('course_status_${course.status}'))),
          ],
        ),
        const SizedBox(height: Space.md),
        if (progress != null) ...[
          Text(t('progress_percent').replaceFirst('{percent}', formatCount(progress.percent, widget.locale))),
          const SizedBox(height: Space.xs),
          LinearProgressIndicator(value: progress.percent / 100),
          if (progress.status == 'completed') ...[
            const SizedBox(height: Space.sm),
            Text(t('course_completed'), style: text.titleSmall),
          ],
        ] else if (course.isPublished && !course.isOwner)
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
            onPressed: _busy ? null : _enroll,
            icon: const Icon(Icons.how_to_reg_outlined),
            label: Text(course.isFree ? t('enroll_free') : t('enroll_paid')),
          ),
        const SizedBox(height: Space.lg),
        Text(t('lessons'), style: text.titleMedium),
        for (final lesson in course.lessons)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              progress != null && progress.completedLessonIds.contains(lesson.id)
                  ? Icons.check_circle
                  : lesson.kind == 'video'
                      ? Icons.play_circle_outline
                      : Icons.article_outlined,
            ),
            title: Text('${formatCount(lesson.position, widget.locale)}. ${lesson.title}'),
            subtitle: lesson.isPreview ? Text(t('preview_lesson')) : null,
            trailing: progress != null || lesson.isPreview || course.isOwner
                ? const Icon(Icons.chevron_right)
                : const Icon(Icons.lock_outline),
            onTap: progress != null || lesson.isPreview || course.isOwner ? () => _openLesson(lesson) : null,
          ),
      ],
    );
  }
}

class LessonScreen extends StatefulWidget {
  const LessonScreen({
    super.key,
    required this.services,
    required this.courseId,
    required this.lessonId,
    required this.enrolled,
    this.locale = AppLocale.bangla,
  });

  final AppServices services;
  final String courseId;
  final String lessonId;
  final bool enrolled;
  final AppLocale locale;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  late Future<LessonInfo> _lesson;
  bool _busy = false;
  bool _completed = false;

  String t(String key) => AppText.get(widget.locale, key);
  LmsApi get _lms => LmsApi(widget.services.api, widget.services.auth);

  @override
  void initState() {
    super.initState();
    _lesson = _lms.lesson(widget.courseId, widget.lessonId);
  }

  Future<void> _complete() async {
    setState(() => _busy = true);
    try {
      await _lms.complete(widget.courseId, widget.lessonId);
      if (!mounted) return;
      setState(() => _completed = true);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('lesson_marked_complete'))));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(apiFailureText(e, widget.locale))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('lesson'))),
      body: SafeArea(
        child: FutureBuilder<LessonInfo>(
          future: _lesson,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return EmptyState(icon: Icons.lock_outline, title: apiFailureText(snapshot.error!, widget.locale));
            }
            final lesson = snapshot.data!;
            final done = _completed || lesson.completed;
            return ListView(
              padding: const EdgeInsets.all(Space.md),
              children: [
                Text(lesson.title, style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: Space.md),
                if (lesson.videoUrl != null) ...[
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.play_circle_outline),
                      title: Text(t('video_lesson')),
                      subtitle: SelectableText(lesson.videoUrl!),
                      trailing: IconButton(
                        tooltip: t('copy_link'),
                        icon: const Icon(Icons.copy),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: lesson.videoUrl!));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('link_copied'))));
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                ],
                if (lesson.body != null) SelectableText(lesson.body!),
                const SizedBox(height: Space.lg),
                if (widget.enrolled)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Space.touch)),
                    onPressed: done || _busy ? null : _complete,
                    icon: Icon(done ? Icons.check_circle : Icons.check),
                    label: Text(done ? t('lesson_done') : t('mark_lesson_complete')),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
