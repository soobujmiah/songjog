import '../../application/auth/auth_service.dart';
import 'api_client.dart';

class CourseInfo {
  const CourseInfo({
    required this.id,
    required this.title,
    required this.summary,
    required this.category,
    required this.pricePoisha,
    required this.status,
    required this.lessonCount,
    this.isOwner = false,
    this.lessons = const [],
    this.progressPercent,
  });

  final String id;
  final String title;
  final String? summary;
  final String? category;
  final int pricePoisha;
  final String status;
  final int lessonCount;
  final bool isOwner;
  final List<LessonInfo> lessons;

  /// Present in "my learning" lists.
  final int? progressPercent;

  bool get isFree => pricePoisha == 0;
  bool get isPublished => status == 'published';

  static CourseInfo fromJson(Map<String, Object?> json) {
    final lessons = json['lessons'];
    final progress = json['progress'];
    return CourseInfo(
      id: '${json['id']}',
      title: '${json['title'] ?? ''}',
      summary: json['summary'] as String?,
      category: json['category'] as String?,
      pricePoisha: _int(json['pricePoisha']),
      status: '${json['status'] ?? 'draft'}',
      lessonCount: _int(json['lessonCount']),
      isOwner: json['isOwner'] == true,
      lessons: lessons is List
          ? [for (final l in lessons) if (l is Map) LessonInfo.fromJson(Map<String, Object?>.from(l))]
          : const [],
      progressPercent: progress is Map ? _int(progress['percent']) : null,
    );
  }
}

class LessonInfo {
  const LessonInfo({
    required this.id,
    required this.position,
    required this.title,
    required this.kind,
    required this.isPreview,
    this.durationMinutes,
    this.body,
    this.videoUrl,
    this.resourceUrl,
    this.completed = false,
  });

  final String id;
  final int position;
  final String title;
  final String kind;
  final bool isPreview;
  final int? durationMinutes;
  final String? body;
  final String? videoUrl;

  /// A file link, for example a Google Drive PDF.
  final String? resourceUrl;
  final bool completed;

  static LessonInfo fromJson(Map<String, Object?> json) => LessonInfo(
        id: '${json['id']}',
        position: _int(json['position']),
        title: '${json['title'] ?? ''}',
        kind: '${json['kind'] ?? 'text'}',
        isPreview: json['isPreview'] == true,
        durationMinutes: json['durationMinutes'] == null ? null : _int(json['durationMinutes']),
        body: json['body'] as String?,
        videoUrl: json['videoUrl'] as String?,
        resourceUrl: json['resourceUrl'] as String?,
        completed: json['completed'] == true,
      );
}

class CourseProgress {
  const CourseProgress({required this.percent, required this.completedLessonIds, required this.status});

  final int percent;
  final Set<String> completedLessonIds;
  final String status;

  static CourseProgress fromJson(Map<String, Object?> json) => CourseProgress(
        percent: _int(json['percent']),
        completedLessonIds: {
          for (final id in (json['completedLessonIds'] is List ? json['completedLessonIds'] as List : const [])) '$id',
        },
        status: '${json['enrollmentStatus'] ?? 'active'}',
      );
}

enum EnrollOutcome { enrolled, alreadyEnrolled, paymentRequired }

int _int(Object? value) => value is int ? value : (value is num ? value.toInt() : int.tryParse('$value') ?? 0);

Map<String, Object?> _map(Object? body) =>
    body is Map ? Map<String, Object?>.from(body) : const <String, Object?>{};

List<Map<String, Object?>> _list(Object? body) =>
    body is List ? [for (final item in body) if (item is Map) Map<String, Object?>.from(item)] : const [];

/// Typed access to the backend LMS module.
class LmsApi {
  const LmsApi(this.api, this.auth);

  final ApiClient api;
  final AuthService auth;

  Future<List<CourseInfo>> catalog({String? search}) async {
    final query = search == null || search.trim().isEmpty ? '' : '?q=${Uri.encodeQueryComponent(search.trim())}';
    return _list(await api.get('/lms/courses$query')).map(CourseInfo.fromJson).toList();
  }

  Future<CourseInfo> course(String id) async {
    if (auth.isSignedIn) {
      final body = await auth.authorized((token) => api.get('/lms/my/courses/$id', token: token));
      return CourseInfo.fromJson(_map(body));
    }
    return CourseInfo.fromJson(_map(await api.get('/lms/courses/$id')));
  }

  Future<CourseProgress?> progress(String courseId) async {
    if (!auth.isSignedIn) return null;
    try {
      final body = await auth.authorized((token) => api.get('/lms/courses/$courseId/progress', token: token));
      return CourseProgress.fromJson(_map(body));
    } on ApiException catch (e) {
      if (e.kind == ApiFailureKind.notFound) return null;
      rethrow;
    }
  }

  Future<EnrollOutcome> enroll(String courseId) async {
    final body = _map(await auth.authorized((token) => api.post('/lms/courses/$courseId/enroll', token: token)));
    switch (body['status']) {
      case 'enrolled':
        return EnrollOutcome.enrolled;
      case 'already_enrolled':
        return EnrollOutcome.alreadyEnrolled;
      default:
        return EnrollOutcome.paymentRequired;
    }
  }

  Future<LessonInfo> lesson(String courseId, String lessonId) async {
    final body = await auth.authorized((token) => api.get('/lms/courses/$courseId/lessons/$lessonId', token: token));
    return LessonInfo.fromJson(_map(body));
  }

  Future<CourseProgress> complete(String courseId, String lessonId) async {
    final body = await auth.authorized(
      (token) => api.post('/lms/courses/$courseId/lessons/$lessonId/complete', token: token),
    );
    return CourseProgress.fromJson(_map(body));
  }

  Future<List<CourseInfo>> learning() async =>
      _list(await auth.authorized((token) => api.get('/lms/learning', token: token))).map(CourseInfo.fromJson).toList();

  Future<List<CourseInfo>> teaching() async =>
      _list(await auth.authorized((token) => api.get('/lms/teaching', token: token))).map(CourseInfo.fromJson).toList();

  Future<CourseInfo> createCourse({required String title, String? summary, String? category}) async {
    final body = await auth.authorized((token) => api.post('/lms/courses', token: token, body: {
          'title': title,
          if (summary != null && summary.isNotEmpty) 'summary': summary,
          if (category != null && category.isNotEmpty) 'category': category,
        }));
    return CourseInfo.fromJson(_map(body));
  }

  Future<void> addLesson(
    String courseId, {
    required String title,
    required String kind,
    String? body,
    String? videoUrl,
    String? resourceUrl,
    bool isPreview = false,
  }) async {
    await auth.authorized((token) => api.post('/lms/courses/$courseId/lessons', token: token, body: {
          'title': title,
          'kind': kind,
          if (body != null && body.isNotEmpty) 'body': body,
          if (videoUrl != null && videoUrl.isNotEmpty) 'videoUrl': videoUrl,
          if (resourceUrl != null && resourceUrl.isNotEmpty) 'resourceUrl': resourceUrl,
          'isPreview': isPreview,
        }));
  }

  Future<CourseInfo> publish(String courseId) async {
    final body = await auth.authorized((token) => api.post('/lms/courses/$courseId/publish', token: token));
    return CourseInfo.fromJson(_map(body));
  }
}
