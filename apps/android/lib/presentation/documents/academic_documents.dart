import 'package:flutter/material.dart';

import '../../domain/models/academic_records.dart';
import '../../domain/models/document_style.dart';
import '../../domain/models/institution_records.dart';
import '../../l10n/app_text.dart';
import '../common/document_kit.dart';
import '../common/ui_kit.dart';

/// The grading chart printed beside results: marks range, letter, point.
const gradeChart = <(String, String, double)>[
  ('৮০-১০০', 'A+', 5),
  ('৭০-৭৯', 'A', 4),
  ('৬০-৬৯', 'A-', 3.5),
  ('৫০-৫৯', 'B', 3),
  ('৪০-৪৯', 'C', 2),
  ('৩৩-৩৯', 'D', 1),
  ('০-৩২', 'F', 0),
];

String _range(String bangla, AppLocale locale) {
  if (locale == AppLocale.bangla) return bangla;
  const digits = '০১২৩৪৫৬৭৮৯';
  return bangla.split('').map((c) {
    final i = digits.indexOf(c);
    return i < 0 ? c : '$i';
  }).join();
}

/// One student's marksheet as printed.
class MarksheetPage extends StatelessWidget {
  const MarksheetPage({
    super.key,
    required this.doc,
    required this.exam,
    required this.student,
    required this.result,
    this.details = const [],
  });

  final DocumentContext doc;
  final Exam exam;
  final Person student;
  final StudentResult result;

  /// Extra labelled details, such as class and roll, in the workspace's words.
  final List<(String, String)> details;

  @override
  Widget build(BuildContext context) {
    final l = doc.locale;
    final modern = doc.style.template == DocumentTemplate.modern;
    final passed = result.passed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: modern ? EdgeInsets.zero : const EdgeInsets.fromLTRB(40, 34, 40, 0),
          child: DocumentLetterhead(doc),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(40, 16, 40, 34),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DocumentTitle(doc, doc.t('marksheet')),
                const SizedBox(height: 6),
                Text('${exam.name} · ${formatDate(exam.heldOn, l)}', textAlign: TextAlign.center, style: paperText(12)),
                const SizedBox(height: 14),
                DocumentFacts([
                  (doc.t('student_name'), student.name),
                  if (student.identifier != null) (doc.t('student_id'), student.identifier!),
                  ...details,
                ]),
                const SizedBox(height: 12),
                DocumentTable(
                  doc: doc,
                  headers: [
                    doc.t('routine_subject'),
                    doc.t('exam_full_marks'),
                    doc.t('marks_obtained'),
                    doc.t('letter_grade'),
                    doc.t('grade_point'),
                  ],
                  flex: const [5, 2, 2, 2, 2],
                  numeric: const {1, 2, 4},
                  rows: [
                    for (final s in result.subjects)
                      [
                        s.subject.name,
                        formatCount(s.subject.fullMarks, l),
                        formatMark(s.obtained, l),
                        s.grade.letter,
                        formatGpa(s.grade.point, l),
                      ],
                    [
                      doc.t('total_marks'),
                      formatCount(result.fullTotal, l),
                      formatMark(result.total, l),
                      result.overallGrade.letter,
                      formatGpa(result.gpa, l),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(border: Border.all(color: doc.accent, width: 1.2)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${doc.t('gpa')}: ${formatGpa(result.gpa, l)} (${result.overallGrade.letter})',
                                style: paperText(14, weight: FontWeight.bold, color: doc.accent)),
                            if (result.position != null)
                              Text(doc.t('merit_position').replaceFirst('{n}', formatCount(result.position!, l)),
                                  style: paperText(12)),
                            const SizedBox(height: 4),
                            Text(
                              doc.t(passed ? 'result_pass' : 'result_fail'),
                              style: paperText(13,
                                  weight: FontWeight.bold, color: passed ? const Color(0xFF1B5E20) : const Color(0xFFB71C1C)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 2,
                      child: DocumentTable(
                        doc: doc,
                        scale: 0.85,
                        headers: [doc.t('grade_marks_range'), doc.t('letter_grade'), doc.t('grade_point')],
                        numeric: const {2},
                        rows: [
                          for (final (range, letter, point) in gradeChart) [_range(range, l), letter, formatGpa(point, l)],
                        ],
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                DocumentSignatures(doc, [doc.t('guardian_signature'), doc.t('class_teacher_signature'), doc.t('head_signature')]),
                DocumentFooter(doc),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A wide page for a class's result sheet; it grows as long as the list.
const resultSheetSize = Size(842, double.infinity);

/// The whole class's result sheet (tabulation sheet): every student's marks
/// in every subject, total, GPA, grade and merit position.
class ResultSheetPage extends StatelessWidget {
  const ResultSheetPage({
    super.key,
    required this.doc,
    required this.exam,
    required this.students,
    required this.results,
    this.groupName,
  });

  final DocumentContext doc;
  final Exam exam;
  final List<Person> students;
  final List<StudentResult> results;
  final String? groupName;

  @override
  Widget build(BuildContext context) {
    final byId = {for (final r in results) r.personId: r};
    final ordered = [...students]..sort((a, b) {
        final x = int.tryParse(a.identifier ?? '');
        final y = int.tryParse(b.identifier ?? '');
        if (x != null && y != null) return x.compareTo(y);
        return (a.identifier ?? a.name).compareTo(b.identifier ?? b.name);
      });
    final passed = results.where((r) => r.passed).length;
    final modern = doc.style.template == DocumentTemplate.modern;
    String mark(SubjectResult s) => s.obtained == null ? '—' : '${formatMark(s.obtained, doc.locale)} (${s.grade.letter})';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: modern ? EdgeInsets.zero : const EdgeInsets.fromLTRB(28, 22, 28, 0),
          child: DocumentLetterhead(doc),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 10, 28, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DocumentTitle(doc, doc.t('result_sheet')),
              const SizedBox(height: 10),
              DocumentFacts([
                (doc.t('exam_name'), exam.name),
                (doc.t('exam_date'), formatDate(exam.heldOn, doc.locale)),
                if (groupName != null) (doc.t('routine_class'), groupName!),
                (doc.t('exam_examinees'), formatCount(students.length, doc.locale)),
                (doc.t('exam_passed'), formatCount(passed, doc.locale)),
                (doc.t('result_pass_rate'),
                    '${formatCount(students.isEmpty ? 0 : (passed * 100 / students.length).round(), doc.locale)}%'),
              ], columns: 3),
              const SizedBox(height: 10),
              DocumentTable(
                doc: doc,
                scale: exam.subjects.length > 6 ? 0.78 : 0.88,
                headers: [
                  doc.t('result_roll'),
                  doc.t('result_name'),
                  for (final s in exam.subjects) s.name,
                  doc.t('result_total'),
                  doc.t('gpa'),
                  doc.t('result_grade'),
                  doc.t('result_position'),
                ],
                flex: [2, 6, for (final _ in exam.subjects) 3, 3, 2, 2, 2],
                numeric: {for (var i = 2; i < exam.subjects.length + 6; i++) i},
                rows: [
                  for (final p in ordered)
                    if (byId[p.id] case final r?)
                      [
                        p.identifier ?? '',
                        p.name,
                        for (final s in r.subjects) mark(s),
                        formatMark(r.total, doc.locale),
                        formatGpa(r.gpa, doc.locale),
                        r.overallGrade.letter,
                        r.position == null ? (r.passed ? '' : doc.t('result_fail')) : formatCount(r.position!, doc.locale),
                      ],
                ],
              ),
              const SizedBox(height: 28),
              DocumentSignatures(doc, [doc.t('result_prepared_by'), doc.t('result_checked_by'), doc.t('head_signature')]),
              DocumentFooter(doc),
            ],
          ),
        ),
      ],
    );
  }
}
