import 'dart:convert';

/// What a lesson holds.
enum LessonKind { text, video, file, quiz }

/// One multiple-choice question in a quiz lesson.
class QuizQuestion {
  const QuizQuestion({required this.question, required this.options, required this.answer});

  final String question;
  final List<String> options;

  /// Index of the right option.
  final int answer;

  bool get valid =>
      question.trim().isNotEmpty && options.length >= 2 && options.every((o) => o.trim().isNotEmpty) &&
      answer >= 0 && answer < options.length;

  Map<String, Object?> toJson() => {'q': question, 'o': options, 'a': answer};

  static QuizQuestion? fromJson(Object? raw) {
    if (raw is! Map || raw['q'] is! String || raw['o'] is! List || raw['a'] is! int) return null;
    final q = QuizQuestion(
      question: raw['q'] as String,
      options: [for (final o in raw['o'] as List) '$o'],
      answer: raw['a'] as int,
    );
    return q.valid ? q : null;
  }
}

class CourseLesson {
  const CourseLesson({
    required this.id,
    required this.title,
    required this.kind,
    this.body,
    this.url,
    this.minutes,
    this.questions = const [],
    this.passPercent = 60,
  });

  final String id;
  final String title;
  final LessonKind kind;

  /// Notes or reading text, shown under the video or file too.
  final String? body;

  /// A YouTube, Google Drive or other https link.
  final String? url;
  final int? minutes;
  final List<QuizQuestion> questions;

  /// The share of right answers that passes a quiz.
  final int passPercent;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'kind': kind.name,
        'body': body,
        'url': url,
        'minutes': minutes,
        'questions': [for (final q in questions) q.toJson()],
        'pass': passPercent,
      };

  static CourseLesson? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String || raw['title'] is! String) return null;
    final kind = LessonKind.values.where((k) => k.name == raw['kind']).firstOrNull ?? LessonKind.text;
    final qs = raw['questions'];
    final pass = raw['pass'];
    return CourseLesson(
      id: raw['id'] as String,
      title: raw['title'] as String,
      kind: kind,
      body: raw['body'] is String ? raw['body'] as String : null,
      url: raw['url'] is String ? raw['url'] as String : null,
      minutes: raw['minutes'] is int ? raw['minutes'] as int : null,
      questions: [if (qs is List) for (final q in qs) ?QuizQuestion.fromJson(q)],
      passPercent: pass is int && pass > 0 && pass <= 100 ? pass : 60,
    );
  }
}

/// A course taught by the institution, kept on the phone. Learners are the
/// students of [groupId] (or of [programId]); with neither, every student.
class LocalCourse {
  const LocalCourse({
    required this.id,
    required this.title,
    required this.createdAt,
    this.summary,
    this.teacher,
    this.groupId,
    this.programId,
    this.lessons = const [],
    this.archived = false,
  });

  final String id;
  final String title;
  final DateTime createdAt;
  final String? summary;
  final String? teacher;
  final String? groupId;
  final String? programId;
  final List<CourseLesson> lessons;
  final bool archived;

  int get minutes => lessons.fold(0, (sum, l) => sum + (l.minutes ?? 0));

  LocalCourse copyWith({
    String? title,
    String? Function()? summary,
    String? Function()? teacher,
    String? Function()? groupId,
    String? Function()? programId,
    List<CourseLesson>? lessons,
    bool? archived,
  }) =>
      LocalCourse(
        id: id,
        createdAt: createdAt,
        title: title ?? this.title,
        summary: summary == null ? this.summary : summary(),
        teacher: teacher == null ? this.teacher : teacher(),
        groupId: groupId == null ? this.groupId : groupId(),
        programId: programId == null ? this.programId : programId(),
        lessons: lessons ?? this.lessons,
        archived: archived ?? this.archived,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'created': createdAt.toIso8601String(),
        'summary': summary,
        'teacher': teacher,
        'group': groupId,
        'program': programId,
        'lessons': [for (final l in lessons) l.toJson()],
        'archived': archived,
      };

  static LocalCourse? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String || raw['title'] is! String) return null;
    String? text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
    final lessons = raw['lessons'];
    return LocalCourse(
      id: raw['id'] as String,
      title: raw['title'] as String,
      createdAt: DateTime.tryParse('${raw['created']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
      summary: text(raw['summary']),
      teacher: text(raw['teacher']),
      groupId: text(raw['group']),
      programId: text(raw['program']),
      lessons: [if (lessons is List) for (final l in lessons) ?CourseLesson.fromJson(l)],
      archived: raw['archived'] == true,
    );
  }
}

/// One learner's place in one course.
class LearnerProgress {
  const LearnerProgress({this.done = const {}, this.quizScores = const {}, this.lastAt});

  /// Lesson ids finished.
  final Set<String> done;

  /// Best quiz score in percent, by lesson id.
  final Map<String, int> quizScores;
  final DateTime? lastAt;

  int percent(LocalCourse course) {
    if (course.lessons.isEmpty) return 0;
    final finished = course.lessons.where((l) => done.contains(l.id)).length;
    return (finished * 100 / course.lessons.length).round();
  }

  bool completed(LocalCourse course) => course.lessons.isNotEmpty && percent(course) == 100;

  Map<String, Object?> toJson() =>
      {'done': done.toList(), 'quiz': quizScores, if (lastAt != null) 'at': lastAt!.toIso8601String()};

  static LearnerProgress fromJson(Object? raw) {
    if (raw is! Map) return const LearnerProgress();
    final done = raw['done'];
    final quiz = raw['quiz'];
    return LearnerProgress(
      done: {if (done is List) for (final d in done) if (d is String) d},
      quizScores: {
        if (quiz is Map)
          for (final e in quiz.entries)
            if (e.key is String && e.value is int) e.key as String: (e.value as int).clamp(0, 100),
      },
      lastAt: DateTime.tryParse('${raw['at']}'),
    );
  }
}

/// Score of a quiz attempt, in percent. [chosen] holds one option index per
/// question, or null where none was picked.
int quizScore(List<QuizQuestion> questions, List<int?> chosen) {
  if (questions.isEmpty) return 0;
  var right = 0;
  for (var i = 0; i < questions.length; i++) {
    if (i < chosen.length && chosen[i] == questions[i].answer) right++;
  }
  return (right * 100 / questions.length).round();
}

/// Every course and every learner's progress.
class CourseBook {
  const CourseBook({this.courses = const [], this.progress = const {}});

  static const storageKey = 'lms_local';

  final List<LocalCourse> courses;

  /// course id → person id → progress.
  final Map<String, Map<String, LearnerProgress>> progress;

  LearnerProgress of(String courseId, String personId) => progress[courseId]?[personId] ?? const LearnerProgress();

  CourseBook withCourse(LocalCourse course) {
    final i = courses.indexWhere((c) => c.id == course.id);
    final list = [...courses];
    if (i < 0) {
      list.add(course);
    } else {
      list[i] = course;
    }
    return CourseBook(courses: list, progress: progress);
  }

  CourseBook withProgress(String courseId, String personId, LearnerProgress value) => CourseBook(
        courses: courses,
        progress: {
          ...progress,
          courseId: {...?progress[courseId], personId: value},
        },
      );

  /// Marks a lesson finished (or not) for one learner.
  CourseBook markDone(String courseId, String personId, String lessonId, bool done, {DateTime? at}) {
    final old = of(courseId, personId);
    final set = {...old.done};
    done ? set.add(lessonId) : set.remove(lessonId);
    return withProgress(courseId, personId,
        LearnerProgress(done: set, quizScores: old.quizScores, lastAt: at ?? DateTime.now()));
  }

  /// Saves a quiz attempt; keeps the best score, and a pass finishes the lesson.
  CourseBook recordQuiz(String courseId, String personId, CourseLesson lesson, int score, {DateTime? at}) {
    final old = of(courseId, personId);
    final best = (old.quizScores[lesson.id] ?? 0) > score ? old.quizScores[lesson.id]! : score;
    final done = {...old.done, if (score >= lesson.passPercent) lesson.id};
    return withProgress(courseId, personId,
        LearnerProgress(done: done, quizScores: {...old.quizScores, lesson.id: best}, lastAt: at ?? DateTime.now()));
  }

  String encode() => jsonEncode({
        'courses': [for (final c in courses) c.toJson()],
        'progress': {
          for (final c in progress.entries) c.key: {for (final p in c.value.entries) p.key: p.value.toJson()},
        },
      });

  static CourseBook decode(String? raw) {
    if (raw == null) return const CourseBook();
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const CourseBook();
      final list = m['courses'];
      final prog = m['progress'];
      return CourseBook(
        courses: [if (list is List) for (final c in list) ?LocalCourse.fromJson(c)],
        progress: {
          if (prog is Map)
            for (final c in prog.entries)
              if (c.key is String && c.value is Map)
                c.key as String: {
                  for (final p in (c.value as Map).entries)
                    if (p.key is String) p.key as String: LearnerProgress.fromJson(p.value),
                },
        },
      );
    } on FormatException {
      return const CourseBook();
    }
  }
}
