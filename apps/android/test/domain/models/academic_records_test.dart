import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/academic_records.dart';

void main() {
  group('Bangladesh grading', () {
    test('letter grades follow the SSC/HSC bands', () {
      expect(gradeFor(80, 100).letter, 'A+');
      expect(gradeFor(79.5, 100).letter, 'A');
      expect(gradeFor(60, 100).letter, 'A-');
      expect(gradeFor(50, 100).letter, 'B');
      expect(gradeFor(40, 100).letter, 'C');
      expect(gradeFor(33, 100).letter, 'D');
      expect(gradeFor(32, 100).letter, 'F');
      expect(gradeFor(40, 50).letter, 'A+');
    });

    test('below the subject pass mark is F whatever the percentage', () {
      expect(gradeFor(20, 50, passMarks: 25).letter, 'F');
      expect(gradeFor(25, 50, passMarks: 25).letter, 'B');
    });
  });

  group('results', () {
    final exam = Exam(
      id: 'e',
      name: 'Annual',
      heldOn: DateTime(2026, 12, 1),
      subjects: const [
        ExamSubject(name: 'Bangla', fullMarks: 100, passMarks: 33),
        ExamSubject(name: 'English', fullMarks: 100, passMarks: 33),
      ],
    );

    test('GPA is the average point; any F or missing mark fails the exam', () {
      final results = computeResults(exam, ['rima', 'karim', 'absent', 'weak'], {
        'rima': {'Bangla': 85, 'English': 72},
        'karim': {'Bangla': 81, 'English': 90},
        'absent': {'Bangla': 90},
        'weak': {'Bangla': 95, 'English': 20},
      });
      final byId = {for (final r in results) r.personId: r};

      expect(byId['rima']!.gpa, 4.5);
      expect(byId['rima']!.overallGrade.letter, 'A');
      expect(byId['rima']!.total, 157);
      expect(byId['karim']!.gpa, 5.0);
      expect(byId['karim']!.position, 1);
      expect(byId['rima']!.position, 2);
      expect(byId['absent']!.passed, isFalse);
      expect(byId['absent']!.gpa, 0);
      expect(byId['absent']!.subjects.last.obtained, isNull);
      expect(byId['weak']!.passed, isFalse);
      expect(byId['weak']!.position, isNull);
      expect(byId['weak']!.overallGrade.letter, 'F');
    });

    test('equal GPA and total share a position', () {
      final results = computeResults(exam, ['a', 'b', 'c'], {
        'a': {'Bangla': 90, 'English': 90},
        'b': {'Bangla': 90, 'English': 90},
        'c': {'Bangla': 85, 'English': 80},
      });
      expect(results.map((r) => r.position), [1, 1, 3]);
    });
  });

  test('routine slots overlap only within the same class and day', () {
    const a = RoutineSlot(id: 'a', groupId: 'g', weekday: 6, startMinute: 600, endMinute: 645, subject: 'Math');
    const b = RoutineSlot(id: 'b', groupId: 'g', weekday: 6, startMinute: 640, endMinute: 700, subject: 'Bangla');
    const c = RoutineSlot(id: 'c', groupId: 'g', weekday: 6, startMinute: 645, endMinute: 700, subject: 'Art');
    const d = RoutineSlot(id: 'd', groupId: 'h', weekday: 6, startMinute: 600, endMinute: 645, subject: 'Math');
    expect(a.overlaps(b), isTrue);
    expect(a.overlaps(c), isFalse);
    expect(a.overlaps(d), isFalse);
  });

  test('certificate serials continue within a year and restart each year', () {
    expect(nextCertificateSerial(2026, const []), '2026/0001');
    expect(nextCertificateSerial(2026, const ['2026/0001', '2026/0009', '2025/0040']), '2026/0010');
    expect(nextCertificateSerial(2027, const ['2026/0010']), '2027/0001');
  });
}
