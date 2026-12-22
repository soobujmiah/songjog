import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../data/remote/api_client.dart';
import '../../data/remote/lms_api.dart';
import '../../l10n/app_text.dart';
import '../auth/sign_in_screen.dart';
import '../common/ui_kit.dart';
import 'course_detail_screen.dart';

/// Published online courses from every institution on the platform.
class CourseCatalogScreen extends StatefulWidget {
  const CourseCatalogScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<CourseCatalogScreen> createState() => _CourseCatalogScreenState();
}

class _CourseCatalogScreenState extends State<CourseCatalogScreen> {
  final _search = TextEditingController();
  late Future<List<CourseInfo>> _courses;

  String t(String key) => AppText.get(widget.locale, key);
  LmsApi get _lms => LmsApi(widget.services.api, widget.services.auth);

  @override
  void initState() {
    super.initState();
    _courses = _lms.catalog();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() => setState(() { _courses = _lms.catalog(search: _search.text); });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('browse_courses'))),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(Space.md),
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _reload(),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: t('search_courses'),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<CourseInfo>>(
                future: _courses,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    final error = snapshot.error!;
                    if (error is ApiException && error.kind == ApiFailureKind.notConfigured) {
                      return EmptyState(
                        icon: Icons.cloud_off_outlined,
                        title: t('online_not_configured_title'),
                        message: t('online_not_configured_message'),
                      );
                    }
                    return LoadFailure(
                      message: apiFailureText(error, widget.locale),
                      retryLabel: t('retry'),
                      onRetry: _reload,
                    );
                  }
                  final courses = snapshot.data!;
                  if (courses.isEmpty) {
                    return EmptyState(icon: Icons.school_outlined, title: t('no_courses_found'));
                  }
                  return RefreshIndicator(
                    onRefresh: () async => _reload(),
                    child: ListView.separated(
                      itemCount: courses.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) => CourseTile(
                        course: courses[index],
                        locale: widget.locale,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => CourseDetailScreen(
                            services: widget.services,
                            courseId: courses[index].id,
                            locale: widget.locale,
                          ),
                        )),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CourseTile extends StatelessWidget {
  const CourseTile({super.key, required this.course, required this.locale, required this.onTap});

  final CourseInfo course;
  final AppLocale locale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    String t(String key) => AppText.get(locale, key);
    final details = <String>[
      t('lesson_count').replaceFirst('{count}', formatCount(course.lessonCount, locale)),
      course.isFree ? t('free') : formatMoney(course.pricePoisha, locale),
      if (!course.isPublished) t('course_status_${course.status}'),
      if (course.progressPercent != null)
        t('progress_percent').replaceFirst('{percent}', formatCount(course.progressPercent!, locale)),
    ];
    return ListTile(
      minVerticalPadding: Space.sm,
      leading: const CircleAvatar(child: Icon(Icons.menu_book_outlined)),
      title: Text(course.title),
      subtitle: Text(details.join(' · ')),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
