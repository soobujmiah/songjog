import 'package:flutter/material.dart';

import '../../application/sale/sale_service.dart';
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
    return Stack(children: [
      Positioned.fill(child: DocumentWatermark(doc: doc)),
      Column(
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
    ),
    ]);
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
    return Stack(children: [
      Positioned.fill(child: DocumentWatermark(doc: doc)),
      Column(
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
                scale: exam.subjects.length > 6 ? 0.72 : 0.82,
                headers: [
                  doc.t('result_roll'),
                  doc.t('result_name'),
                  for (final s in exam.subjects) s.name,
                  doc.t('result_total'),
                  doc.t('gpa'),
                  doc.t('result_grade'),
                  doc.t('result_position'),
                ],
                flex: [2, 6, for (final _ in exam.subjects) 3, 3, 3, 2, 3],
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
                        r.position == null ? (r.passed ? '' : doc.t('result_failed_short')) : formatCount(r.position!, doc.locale),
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
    ),
    ]);
  }
}

/// Exam admit cards for a class, two to a row on a long A4-wide page.
class AdmitCardsPage extends StatelessWidget {
  const AdmitCardsPage({super.key, required this.doc, required this.exam, required this.students, this.groupName});

  final DocumentContext doc;
  final Exam exam;
  final List<Person> students;
  final String? groupName;

  @override
  Widget build(BuildContext context) {
    final cards = [for (final s in students) _card(s)];
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += 2) {
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: cards[i]),
            const SizedBox(width: 14),
            Expanded(child: i + 1 < cards.length ? cards[i + 1] : const SizedBox()),
          ]),
        ),
      ));
    }
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
    );
  }

  Widget _card(Person s) {
    final logo = doc.style.logoPng;
    return Container(
      decoration: BoxDecoration(border: Border.all(color: doc.accent, width: 1.2), borderRadius: BorderRadius.circular(6)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Container(
          color: doc.accent,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(children: [
            if (logo != null)
              Container(
                width: 22,
                height: 22,
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.all(2),
                color: Colors.white,
                child: Image.memory(logo, fit: BoxFit.contain),
              ),
            Expanded(child: Text(doc.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: paperText(10, weight: FontWeight.w700, color: Colors.white))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Center(child: Text(doc.t('admit_card'), style: paperText(12, weight: FontWeight.w700, color: doc.accent))),
            Center(child: Text(exam.name, style: paperText(9.5))),
            const SizedBox(height: 6),
            _line(doc.t('result_name'), s.name),
            if (s.identifier != null) _line(doc.t('result_roll'), s.identifier!),
            if (groupName != null) _line(doc.t('routine_class'), groupName!),
            _line(doc.t('exam_date'), formatDate(exam.heldOn, doc.locale)),
            _line(doc.t('subjects'), exam.subjects.map((x) => x.name).join(', ')),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: Text(doc.t('admit_card_note'), style: paperText(6.5, color: paperMuted))),
              const SizedBox(width: 6),
              Column(mainAxisSize: MainAxisSize.min, children: [
                if (doc.style.signaturePng != null)
                  SizedBox(height: 18, width: 70, child: Image.memory(doc.style.signaturePng!, fit: BoxFit.contain)),
                Container(width: 70, height: 0.6, color: paperInk),
                Text(doc.style.signatoryTitle ?? doc.t('head_signature'), style: paperText(6.5)),
              ]),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Text('$label: $value', style: paperText(9, height: 1.3)),
      );
}

/// A notice as printed or shared: letterhead, notice number, date and time,
/// who it is for, the text, and the signatory.
class NoticePage extends StatelessWidget {
  const NoticePage({super.key, required this.doc, required this.notice, required this.audience, this.holiday});

  final DocumentContext doc;
  final Notice notice;
  final String audience;

  /// Days off the notice announces, as printed text.
  final String? holiday;

  @override
  Widget build(BuildContext context) {
    final modern = doc.style.template == DocumentTemplate.modern;
    final at = notice.publishedAt;
    final serial = '${at.year}/${(notice.id.hashCode.abs() % 10000).toString().padLeft(4, '0')}';
    final number = doc.locale == AppLocale.bangla ? toBanglaDigits(serial) : serial;
    return DocumentFrame(
      doc: doc,
      child: Stack(children: [
        Positioned.fill(child: DocumentWatermark(doc: doc)),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: modern ? EdgeInsets.zero : const EdgeInsets.fromLTRB(32, 26, 32, 0),
            child: DocumentLetterhead(doc),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(40, 12, 40, 28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text('${doc.t('notice_number')}: $number', style: paperText(11))),
                  Text('${doc.t('cert_date')}: ${formatDate(at, doc.locale)}, ${formatTime(at, doc.locale)}', style: paperText(11)),
                ]),
                const SizedBox(height: 18),
                DocumentTitle(doc, doc.t('notice_heading'), scale: 1.15),
                const SizedBox(height: 18),
                Text('${doc.t('notice_to')}: $audience', style: paperText(12, weight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text('${doc.t('notice_subject')}: ${notice.title}', style: paperText(13, weight: FontWeight.w700)),
                if (holiday != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: doc.accent.withValues(alpha: 0.08), border: Border(left: BorderSide(color: doc.accent, width: 3))),
                    child: Text(holiday!, style: paperText(12, weight: FontWeight.w600, color: doc.accent)),
                  ),
                ],
                const SizedBox(height: 14),
                Expanded(child: Text(notice.body, textAlign: TextAlign.justify, style: paperText(13.5, height: 1.85))),
                DocumentSignatures(doc, [doc.t('head_signature')]),
                const SizedBox(height: 6),
                Row(children: [DocumentSeal(doc: doc), const SizedBox(width: 10), Expanded(child: DocumentFooter(doc))]),
              ]),
            ),
          ),
        ]),
      ]),
    );
  }
}
