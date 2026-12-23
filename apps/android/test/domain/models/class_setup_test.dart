import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/domain/models/academic_records.dart';
import 'package:songjog/domain/models/class_setup.dart';
import 'package:songjog/domain/models/document_style.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/application/onboarding/workspace_categories.dart';

void main() {
  test('class setup keeps seats, teacher and subjects', () {
    const book = ClassSetupBook();
    final next = book
        .withGroup('g1', const GroupSetup(seats: 40, teacher: 'Rahima', room: '201', subjects: [
          ExamSubject(name: 'Bangla', fullMarks: 100, passMarks: 33),
          ExamSubject(name: 'Math', fullMarks: 100, passMarks: 33),
        ]))
        .withProgramSeats('p1', 25);
    final back = ClassSetupBook.decode(next.encode());
    expect(back.group('g1').seats, 40);
    expect(back.group('g1').teacher, 'Rahima');
    expect(back.group('g1').subjects.map((s) => s.name), ['Bangla', 'Math']);
    expect(back.programSeats['p1'], 25);
    expect(back.group('none').subjects, isEmpty);
    expect(back.withProgramSeats('p1', null).programSeats.containsKey('p1'), isFalse);
  });

  test('bad saved data is ignored, not trusted', () {
    final raw = jsonEncode({
      'groups': {
        'g1': {
          'seats': -3,
          'subjects': [
            {'name': 'Ok', 'full': 50, 'pass': 17},
            {'name': 'Bad', 'full': 50, 'pass': 80},
          ],
        },
      },
      'program_seats': {'p1': 0},
    });
    final book = ClassSetupBook.decode(raw);
    expect(book.group('g1').seats, isNull);
    expect(book.group('g1').subjects.map((s) => s.name), ['Ok']);
    expect(book.programSeats, isEmpty);
    expect(ClassSetupBook.decode('not json').groups, isEmpty);
  });

  test('seat limit', () {
    expect(seatsFull(null, 500), isFalse);
    expect(seatsFull(30, 29), isFalse);
    expect(seatsFull(30, 30), isTrue);
  });

  test('signature image survives saving the document style', () {
    final png = Uint8List.fromList([137, 80, 78, 71, 1, 2, 3]);
    final style = const DocumentStyle().copyWith(signaturePng: () => png);
    final back = DocumentStyle.fromJson(jsonDecode(jsonEncode(style.toJson())) as Map<String, Object?>);
    expect(back.signaturePng, png);
    expect(back.copyWith(signaturePng: () => null).signaturePng, isNull);
  });

  test('institute is its own education type, apart from coaching', () {
    expect(WorkspaceCategories.institution, contains(BusinessType.institute));
    expect(WorkspaceCategories.institution, contains(BusinessType.coaching));
  });
}
