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
