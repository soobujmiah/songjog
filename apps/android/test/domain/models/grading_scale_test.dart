import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/academic_records.dart';

void main() {
  test('the standard scale matches the board grades', () {
    expect(gradeFor(80, 100).letter, 'A+');
    expect(gradeFor(79, 100).letter, 'A');
    expect(gradeFor(33, 100).letter, 'D');
    expect(gradeFor(32, 100).isFail, isTrue);
    expect(gradeFor(50, 100, passMarks: 60).isFail, isTrue);
  });

  test('an institution scale changes subject and overall grades', () {
    const scale = GradingScale([GradeBand(90, 'O', 10), GradeBand(75, 'A', 8), GradeBand(40, 'P', 4)]);
    expect(gradeFor(91, 100, scale: scale).letter, 'O');
    expect(gradeFor(39, 100, scale: scale).isFail, isTrue);
    final exam = Exam(
      id: 'e',
      name: 'Final',
      heldOn: DateTime(2026, 12, 1),
      subjects: const [ExamSubject(name: 'Maths', fullMarks: 100, passMarks: 0), ExamSubject(name: 'English', fullMarks: 100, passMarks: 0)],
    );
    final r = computeResults(exam, ['a'], {'a': {'Maths': 95, 'English': 80}}, scale: scale).single;
    expect(r.gpa, 9);
    expect(r.overallGrade.letter, 'A');
  });

  test('a damaged saved scale falls back to the standard one', () {
    expect(GradingScale.decode('junk').bands.length, 6);
    expect(GradingScale.decode('[]').bands.first.letter, 'A+');
    const scale = GradingScale([GradeBand(40, 'P', 4), GradeBand(90, 'O', 10)]);
    expect(GradingScale.decode(scale.encode()).bands.first.letter, 'O');
  });
}
