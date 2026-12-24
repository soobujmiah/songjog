import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/local_course.dart';

void main() {
  const quiz = CourseLesson(
    id: 'l2',
    title: 'Quiz',
    kind: LessonKind.quiz,
    passPercent: 50,
    questions: [
      QuizQuestion(question: '2+2', options: ['3', '4'], answer: 1),
      QuizQuestion(question: '3+3', options: ['6', '7'], answer: 0),
    ],
  );
  final course = LocalCourse(
    id: 'c1',
    title: 'Math',
    createdAt: DateTime(2026, 12, 23),
    groupId: 'g1',
    lessons: const [CourseLesson(id: 'l1', title: 'Intro', kind: LessonKind.video, url: 'https://youtu.be/abcdefghijk'), quiz],
  );

  test('quiz score and pass finishes the lesson, best score kept', () {
    expect(quizScore(quiz.questions, [1, 1]), 50);
    expect(quizScore(quiz.questions, [1, 0]), 100);
    var book = const CourseBook().withCourse(course);
    book = book.recordQuiz('c1', 'p1', quiz, 0);
    expect(book.of('c1', 'p1').done, isEmpty);
    book = book.recordQuiz('c1', 'p1', quiz, 100).recordQuiz('c1', 'p1', quiz, 50);
    expect(book.of('c1', 'p1').quizScores['l2'], 100);
    expect(book.of('c1', 'p1').percent(course), 50);
    book = book.markDone('c1', 'p1', 'l1', true);
    expect(book.of('c1', 'p1').completed(course), isTrue);
    book = book.markDone('c1', 'p1', 'l1', false);
    expect(book.of('c1', 'p1').completed(course), isFalse);
  });

  test('course book survives saving', () {
    final book = const CourseBook().withCourse(course).markDone('c1', 'p1', 'l1', true);
    final back = CourseBook.decode(book.encode());
    expect(back.courses.single.title, 'Math');
    expect(back.courses.single.groupId, 'g1');
    expect(back.courses.single.lessons.map((l) => l.kind), [LessonKind.video, LessonKind.quiz]);
    expect(back.courses.single.lessons[1].questions.length, 2);
    expect(back.of('c1', 'p1').done, {'l1'});
    expect(CourseBook.decode('{bad').courses, isEmpty);
  });

  test('a broken quiz question is dropped when read back', () {
    final lesson = CourseLesson.fromJson({
      'id': 'x',
      'title': 'Q',
      'kind': 'quiz',
      'questions': [
        {'q': 'ok', 'o': ['a', 'b'], 'a': 1},
        {'q': 'bad', 'o': ['a'], 'a': 3},
      ],
    })!;
    expect(lesson.questions.length, 1);
  });
}
