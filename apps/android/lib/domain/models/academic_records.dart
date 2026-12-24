/// School and institute records beyond people and fees: notices, the weekly
/// class routine, exams with marks and grades, and issued certificates.
///
/// Grades follow the institution's grading scale, by default the Bangladesh
/// secondary scale (SSC/HSC): 80+ A+ 5.00, 70+ A 4.00, 60+ A- 3.50,
/// 50+ B 3.00, 40+ C 2.00, 33+ D 1.00, below 33 F. A student who fails any
/// subject gets GPA 0.00 and fails the exam.
library;

import 'grading_scale.dart';

export 'grading_scale.dart';

class Notice {
  const Notice({
    required this.id,
    required this.title,
    required this.body,
    required this.publishedAt,
    this.groupId,
    this.pinned = false,
  });

  final String id;
  final String title;
  final String body;
  final DateTime publishedAt;

  /// Null means everyone; otherwise one class or group.
  final String? groupId;
  final bool pinned;
}

/// One period of the weekly routine. [weekday] uses [DateTime.monday] (1)
/// to [DateTime.sunday] (7); times are minutes after midnight.
class RoutineSlot {
  const RoutineSlot({
    required this.id,
    required this.groupId,
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
    required this.subject,
    this.teacher,
    this.room,
  }) : assert(weekday >= 1 && weekday <= 7),
       assert(startMinute >= 0 && endMinute > startMinute && endMinute <= 24 * 60);

  final String id;
  final String groupId;
  final int weekday;
  final int startMinute;
  final int endMinute;
  final String subject;
  final String? teacher;
  final String? room;

  /// True when this slot and [other] share a class, a day and some time.
  bool overlaps(RoutineSlot other) =>
      other.id != id &&
      other.groupId == groupId &&
      other.weekday == weekday &&
      other.startMinute < endMinute &&
      startMinute < other.endMinute;
}

class ExamSubject {
  const ExamSubject({required this.name, required this.fullMarks, required this.passMarks})
      : assert(fullMarks > 0 && passMarks >= 0 && passMarks <= fullMarks);

  final String name;
  final int fullMarks;
  final int passMarks;
}

class Exam {
  const Exam({
    required this.id,
    required this.name,
    required this.heldOn,
    required this.subjects,
    this.groupId,
  });

  final String id;
  final String name;
  final DateTime heldOn;

  /// The class sitting the exam; null for an open exam.
  final String? groupId;
  final List<ExamSubject> subjects;
}

class LetterGrade {
  const LetterGrade(this.letter, this.point);

  final String letter;
  final double point;

  bool get isFail => point == 0;
}

/// Grade for a subject from marks obtained out of [fullMarks]. A subject
/// below its own pass mark is F whatever the percentage says.
LetterGrade gradeFor(double obtained, int fullMarks, {int? passMarks, GradingScale scale = GradingScale.standard}) {
  if (passMarks != null && obtained < passMarks) return const LetterGrade('F', 0);
  final percent = fullMarks == 0 ? 0.0 : obtained * 100 / fullMarks;
  final band = scale.forPercent(percent);
  return band == null ? const LetterGrade('F', 0) : LetterGrade(band.letter, band.point);
}

class SubjectResult {
  const SubjectResult({required this.subject, required this.obtained, required this.grade});

  final ExamSubject subject;

  /// Null when no mark was entered (counted as absent, grade F).
  final double? obtained;
  final LetterGrade grade;
}

class StudentResult {
  const StudentResult({
    required this.personId,
    required this.subjects,
    required this.total,
    required this.fullTotal,
    required this.gpa,
    required this.passed,
    this.position,
    this.scale = GradingScale.standard,
  });

  final GradingScale scale;
  final String personId;
  final List<SubjectResult> subjects;
  final double total;
  final int fullTotal;

  /// Average grade point over all subjects, 0 when any subject is failed.
  final double gpa;
  final bool passed;

  /// Merit position among those who passed (1 = first), by GPA then total.
  final int? position;

  double get percent => fullTotal == 0 ? 0 : total * 100 / fullTotal;

  LetterGrade get overallGrade {
    if (!passed) return const LetterGrade('F', 0);
    final band = scale.forPoint(gpa);
    return band == null ? const LetterGrade('F', 0) : LetterGrade(band.letter, band.point);
  }

  StudentResult withPosition(int? value) => StudentResult(
        personId: personId,
        subjects: subjects,
        total: total,
        fullTotal: fullTotal,
        gpa: gpa,
        passed: passed,
        position: value,
        scale: scale,
      );
}

/// Results for every student in [personIds]. [marks] maps person id to
/// subject name to marks obtained.
List<StudentResult> computeResults(
  Exam exam,
  Iterable<String> personIds,
  Map<String, Map<String, double>> marks, {
  GradingScale scale = GradingScale.standard,
}) {
  final results = <StudentResult>[];
  for (final personId in personIds) {
    final own = marks[personId] ?? const <String, double>{};
    final subjects = <SubjectResult>[];
    var total = 0.0;
    var fullTotal = 0;
    var points = 0.0;
    var failed = false;
    for (final subject in exam.subjects) {
      final obtained = own[subject.name];
      final grade = obtained == null
          ? const LetterGrade('F', 0)
          : gradeFor(obtained, subject.fullMarks, passMarks: subject.passMarks, scale: scale);
      subjects.add(SubjectResult(subject: subject, obtained: obtained, grade: grade));
      total += obtained ?? 0;
      fullTotal += subject.fullMarks;
      points += grade.point;
      if (grade.isFail) failed = true;
    }
    final gpa = failed || exam.subjects.isEmpty ? 0.0 : points / exam.subjects.length;
    results.add(StudentResult(
      personId: personId,
      subjects: subjects,
      total: total,
      fullTotal: fullTotal,
      gpa: double.parse(gpa.toStringAsFixed(2)),
      passed: !failed && exam.subjects.isNotEmpty,
      scale: scale,
    ));
  }
  final passed = results.where((r) => r.passed).toList()
    ..sort((a, b) {
      final byGpa = b.gpa.compareTo(a.gpa);
      return byGpa != 0 ? byGpa : b.total.compareTo(a.total);
    });
  final positions = <String, int>{};
  for (var i = 0; i < passed.length; i++) {
    final tiedWithPrevious = i > 0 && passed[i].gpa == passed[i - 1].gpa && passed[i].total == passed[i - 1].total;
    positions[passed[i].personId] = tiedWithPrevious ? positions[passed[i - 1].personId]! : i + 1;
  }
  return [for (final r in results) r.withPosition(positions[r.personId])];
}

enum CertificateKind {
  testimonial,
  character,
  study,
  completion,

  /// For members of an association or nonprofit.
  membership,

  /// Thanks for service, for volunteers and donors.
  appreciation,
}

/// The certificates that suit each kind of person.
List<CertificateKind> certificateKindsFor(bool members) => members
    ? const [CertificateKind.membership, CertificateKind.appreciation, CertificateKind.character]
    : const [CertificateKind.testimonial, CertificateKind.character, CertificateKind.study, CertificateKind.completion];

/// A certificate as issued. The text is stored exactly as printed so a
/// reprint matches the original; certificates are never edited or deleted.
class IssuedCertificate {
  const IssuedCertificate({
    required this.id,
    required this.personId,
    required this.kind,
    required this.serial,
    required this.issuedOn,
    required this.text,
  });

  final String id;
  final String personId;
  final CertificateKind kind;

  /// Running number per institution, e.g. 2026/0007.
  final String serial;
  final DateTime issuedOn;
  final String text;
}

/// The next serial for [year] given serials already issued.
String nextCertificateSerial(int year, Iterable<String> issued) {
  var highest = 0;
  final prefix = '$year/';
  for (final serial in issued) {
    if (!serial.startsWith(prefix)) continue;
    final n = int.tryParse(serial.substring(prefix.length));
    if (n != null && n > highest) highest = n;
  }
  return '$prefix${(highest + 1).toString().padLeft(4, '0')}';
}
