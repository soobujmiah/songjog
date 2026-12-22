import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../data/remote/lms_api.dart';
import '../../l10n/app_text.dart';
import '../auth/sign_in_screen.dart';
import '../common/ui_kit.dart';
import 'course_catalog_screen.dart';
import 'course_detail_screen.dart';

/// Courses the signed-in learner is enrolled in, with progress.
class MyLearningScreen extends StatefulWidget {
  const MyLearningScreen({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<MyLearningScreen> createState() => _MyLearningScreenState();
}

class _MyLearningScreenState extends State<MyLearningScreen> {
  late Future<List<CourseInfo>> _courses;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _courses = LmsApi(widget.services.api, widget.services.auth).learning();
  }

  void _reload() => setState(() {
        _courses = LmsApi(widget.services.api, widget.services.auth).learning();
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('my_learning'))),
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
              return EmptyState(
                icon: Icons.play_lesson_outlined,
                title: t('no_enrollments'),
                action: OutlinedButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => CourseCatalogScreen(services: widget.services, locale: widget.locale),
                  )),
                  child: Text(t('browse_courses')),
                ),
              );
            }
            return ListView.separated(
              itemCount: courses.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) => CourseTile(
                course: courses[index],
                locale: widget.locale,
                onTap: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => CourseDetailScreen(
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
