import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/data/institution/academic_repository.dart';
import 'package:songjog/data/local/sqlite_store.dart';
import 'package:songjog/domain/models/academic_records.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void _contract(String label, Future<(AcademicRepository, Future<void> Function())> Function() create) {
  group(label, () {
    late AcademicRepository repo;
    late Future<void> Function() dispose;

    setUp(() async {
      final created = await create();
      repo = created.$1;
      dispose = created.$2;
    });

    tearDown(() => dispose());

    test('notices: pinned first, then newest; a class sees its own and general ones', () async {
      await repo.saveNotice(Notice(id: 'a', title: 'Old', body: 'x', publishedAt: DateTime(2026, 12, 1)));
      await repo.saveNotice(Notice(id: 'b', title: 'New', body: 'x', publishedAt: DateTime(2026, 12, 10)));
      await repo.saveNotice(Notice(id: 'c', title: 'Pinned', body: 'x', publishedAt: DateTime(2026, 11, 1), pinned: true));
      await repo.saveNotice(Notice(id: 'd', title: 'Class 7', body: 'x', publishedAt: DateTime(2026, 12, 11), groupId: 'g7'));
      expect((await repo.getNotices()).map((n) => n.id), ['c', 'd', 'b', 'a']);
      expect((await repo.getNotices(groupId: 'g6')).map((n) => n.id), ['c', 'b', 'a']);
      await repo.removeNotice('c');
      expect((await repo.getNotices()).first.id, 'd');
    });

    test('routine is ordered by day and time per class', () async {
      await repo.saveRoutineSlot(const RoutineSlot(
          id: 's2', groupId: 'g', weekday: DateTime.sunday, startMinute: 600, endMinute: 645, subject: 'Math'));
      await repo.saveRoutineSlot(const RoutineSlot(
          id: 's1', groupId: 'g', weekday: DateTime.monday, startMinute: 660, endMinute: 705, subject: 'Bangla'));
      await repo.saveRoutineSlot(const RoutineSlot(
          id: 's0', groupId: 'g', weekday: DateTime.monday, startMinute: 600, endMinute: 645, subject: 'English'));
      await repo.saveRoutineSlot(const RoutineSlot(
          id: 'o', groupId: 'other', weekday: DateTime.monday, startMinute: 600, endMinute: 645, subject: 'Art'));
      expect((await repo.getRoutine('g')).map((s) => s.id), ['s0', 's1', 's2']);
      await repo.removeRoutineSlot('s1');
      expect((await repo.getRoutine('g')).length, 2);
    });

    test('exams keep their subjects; marks can be corrected and cleared', () async {
      final exam = Exam(
        id: 'e1',
        name: 'Half-yearly',
        heldOn: DateTime(2026, 6, 1),
        groupId: 'g',
        subjects: const [
          ExamSubject(name: 'Bangla', fullMarks: 100, passMarks: 33),
          ExamSubject(name: 'Math', fullMarks: 50, passMarks: 17),
        ],
      );
      await repo.saveExam(exam);
      final loaded = await repo.getExam('e1');
      expect(loaded!.subjects.map((s) => '${s.name}/${s.fullMarks}/${s.passMarks}'), ['Bangla/100/33', 'Math/50/17']);
      expect((await repo.getExams()).single.groupId, 'g');

      await repo.saveMarks('e1', 'p1', {'Bangla': 70, 'Math': 40});
      await repo.saveMarks('e1', 'p1', {'Bangla': 72.5, 'Math': null});
      expect(await repo.getMarks('e1'), {
        'p1': {'Bangla': 72.5},
      });
    });

    test('certificates get running serials per year and are listed newest first', () async {
      String compose(String serial) => 'Certificate $serial';
      final first = await repo.issueCertificate(
          id: 'c1', personId: 'p1', kind: CertificateKind.testimonial, issuedOn: DateTime(2026, 3, 1), compose: compose);
      final second = await repo.issueCertificate(
          id: 'c2', personId: 'p2', kind: CertificateKind.study, issuedOn: DateTime(2026, 4, 1), compose: compose);
      final nextYear = await repo.issueCertificate(
          id: 'c3', personId: 'p1', kind: CertificateKind.character, issuedOn: DateTime(2027, 1, 5), compose: compose);
      expect(first.serial, '2026/0001');
      expect(second.serial, '2026/0002');
      expect(second.text, 'Certificate 2026/0002');
      expect(nextYear.serial, '2027/0001');
      expect((await repo.getCertificates()).map((c) => c.id), ['c3', 'c2', 'c1']);
      expect((await repo.getCertificates(personId: 'p1')).map((c) => c.kind),
          [CertificateKind.character, CertificateKind.testimonial]);
    });
  });
}

void main() {
  sqfliteFfiInit();

  _contract('in-memory', () async => (InMemoryAcademicRepository(), () async {}));

  _contract('sqlite', () async {
    final dir = await Directory.systemTemp.createTemp('songjog_acad_');
    final store = await SqliteStore.open(
      databasePath: '${dir.path}/songjog.db',
      factory: databaseFactoryFfiNoIsolate,
    );
    return (
      SqliteAcademicRepository(store.database),
      () async {
        await store.close();
        await dir.delete(recursive: true);
      },
    );
  });
}
