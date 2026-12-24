import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../domain/models/academic_records.dart';

/// Local persistence for notices, the class routine, exams, marks and
/// certificates (schema v5).
///
/// Issued certificates are append-only: the serial and printed text never
/// change. Marks can be corrected until results are shared.
abstract interface class AcademicRepository {
  Future<void> saveNotice(Notice notice);
  Future<void> removeNotice(String id);

  /// Pinned first, then newest. [groupId] keeps notices for everyone plus
  /// that class.
  Future<List<Notice>> getNotices({String? groupId});

  Future<void> saveRoutineSlot(RoutineSlot slot);
  Future<void> removeRoutineSlot(String id);

  /// Ordered by weekday, then start time.
  Future<List<RoutineSlot>> getRoutine(String groupId);

  Future<void> saveExam(Exam exam);

  /// Newest first.
  Future<List<Exam>> getExams();
  Future<Exam?> getExam(String id);

  /// Sets one student's marks for an exam. A null value clears that
  /// subject's mark.
  Future<void> saveMarks(String examId, String personId, Map<String, double?> marks);

  /// Person id → subject name → marks obtained.
  Future<Map<String, Map<String, double>>> getMarks(String examId);

  /// Assigns the next serial for the year and stores the certificate, in
  /// one step. [compose] builds the printed text from the serial.
  Future<IssuedCertificate> issueCertificate({
    required String id,
    required String personId,
    required CertificateKind kind,
    required DateTime issuedOn,
    required String Function(String serial) compose,
  });

  /// Newest first.
  Future<List<IssuedCertificate>> getCertificates({String? personId});
}

int _noticeOrder(Notice a, Notice b) {
  if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
  return b.publishedAt.compareTo(a.publishedAt);
}

int _slotOrder(RoutineSlot a, RoutineSlot b) {
  final byDay = a.weekday.compareTo(b.weekday);
  return byDay != 0 ? byDay : a.startMinute.compareTo(b.startMinute);
}

class InMemoryAcademicRepository implements AcademicRepository {
  final Map<String, Notice> _notices = {};
  final Map<String, RoutineSlot> _slots = {};
  final Map<String, Exam> _exams = {};
  final Map<String, Map<String, Map<String, double>>> _marks = {};
  final List<IssuedCertificate> _certificates = [];

  @override
  Future<void> saveNotice(Notice notice) async => _notices[notice.id] = notice;

  @override
  Future<void> removeNotice(String id) async => _notices.remove(id);

  @override
  Future<List<Notice>> getNotices({String? groupId}) async => _notices.values
      .where((n) => groupId == null || n.groupId == null || n.groupId == groupId)
      .toList()
    ..sort(_noticeOrder);

  @override
  Future<void> saveRoutineSlot(RoutineSlot slot) async => _slots[slot.id] = slot;

  @override
  Future<void> removeRoutineSlot(String id) async => _slots.remove(id);

  @override
  Future<List<RoutineSlot>> getRoutine(String groupId) async =>
      _slots.values.where((s) => s.groupId == groupId).toList()..sort(_slotOrder);

  @override
  Future<void> saveExam(Exam exam) async => _exams[exam.id] = exam;

  @override
  Future<List<Exam>> getExams() async =>
      _exams.values.toList()..sort((a, b) => b.heldOn.compareTo(a.heldOn));

  @override
  Future<Exam?> getExam(String id) async => _exams[id];

  @override
  Future<void> saveMarks(String examId, String personId, Map<String, double?> marks) async {
    final own = _marks.putIfAbsent(examId, () => {}).putIfAbsent(personId, () => {});
    marks.forEach((subject, value) {
      if (value == null) {
        own.remove(subject);
      } else {
        own[subject] = value;
      }
    });
  }

  @override
  Future<Map<String, Map<String, double>>> getMarks(String examId) async => {
        for (final entry in (_marks[examId] ?? const <String, Map<String, double>>{}).entries)
          entry.key: Map.of(entry.value),
      };

  @override
  Future<IssuedCertificate> issueCertificate({
    required String id,
    required String personId,
    required CertificateKind kind,
    required DateTime issuedOn,
    required String Function(String serial) compose,
  }) async {
    final serial = nextCertificateSerial(issuedOn.year, _certificates.map((c) => c.serial));
    final certificate = IssuedCertificate(
      id: id,
      personId: personId,
      kind: kind,
      serial: serial,
      issuedOn: issuedOn,
      text: compose(serial),
    );
    _certificates.add(certificate);
    return certificate;
  }

  @override
  Future<List<IssuedCertificate>> getCertificates({String? personId}) async => _certificates
      .where((c) => personId == null || c.personId == personId)
      .toList()
      .reversed
      .toList();
}

class SqliteAcademicRepository implements AcademicRepository {
  SqliteAcademicRepository(this._db);

  final Database _db;

  static Notice _notice(Map<String, Object?> row) => Notice(
        id: row['id']! as String,
        title: row['title']! as String,
        body: row['body']! as String,
        publishedAt: DateTime.fromMillisecondsSinceEpoch(row['published_at']! as int),
        groupId: row['group_id'] as String?,
        pinned: (row['pinned']! as int) == 1,
      );

  static RoutineSlot _slot(Map<String, Object?> row) => RoutineSlot(
        id: row['id']! as String,
        groupId: row['group_id']! as String,
        weekday: row['weekday']! as int,
        startMinute: row['start_minute']! as int,
        endMinute: row['end_minute']! as int,
        subject: row['subject']! as String,
        teacher: row['teacher'] as String?,
        room: row['room'] as String?,
      );

  static Exam _exam(Map<String, Object?> row) {
    final decoded = jsonDecode(row['subjects']! as String) as List<Object?>;
    return Exam(
      id: row['id']! as String,
      name: row['name']! as String,
      heldOn: DateTime.fromMillisecondsSinceEpoch(row['held_on']! as int),
      groupId: row['group_id'] as String?,
      subjects: [
        for (final item in decoded)
          if (item is Map)
            ExamSubject(
              name: item['name']! as String,
              fullMarks: item['full']! as int,
              passMarks: item['pass']! as int,
            ),
      ],
    );
  }

  static IssuedCertificate _certificate(Map<String, Object?> row) => IssuedCertificate(
        id: row['id']! as String,
        personId: row['person_id']! as String,
        kind: CertificateKind.values.byName(row['kind']! as String),
        serial: row['serial']! as String,
        issuedOn: DateTime.fromMillisecondsSinceEpoch(row['issued_on']! as int),
        text: row['text']! as String,
      );

  @override
  Future<void> saveNotice(Notice notice) => _db.insert(
        'acad_notices',
        {
          'id': notice.id,
          'title': notice.title,
          'body': notice.body,
          'published_at': notice.publishedAt.millisecondsSinceEpoch,
          'group_id': notice.groupId,
          'pinned': notice.pinned ? 1 : 0,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<void> removeNotice(String id) => _db.delete('acad_notices', where: 'id = ?', whereArgs: [id]);

  @override
  Future<List<Notice>> getNotices({String? groupId}) async {
    final rows = groupId == null
        ? await _db.query('acad_notices')
        : await _db.query('acad_notices', where: 'group_id IS NULL OR group_id = ?', whereArgs: [groupId]);
    return rows.map(_notice).toList()..sort(_noticeOrder);
  }

  @override
  Future<void> saveRoutineSlot(RoutineSlot slot) => _db.insert(
        'acad_routine',
        {
          'id': slot.id,
          'group_id': slot.groupId,
          'weekday': slot.weekday,
          'start_minute': slot.startMinute,
          'end_minute': slot.endMinute,
          'subject': slot.subject,
          'teacher': slot.teacher,
          'room': slot.room,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<void> removeRoutineSlot(String id) => _db.delete('acad_routine', where: 'id = ?', whereArgs: [id]);

  @override
  Future<List<RoutineSlot>> getRoutine(String groupId) async {
    final rows = await _db.query(
      'acad_routine',
      where: 'group_id = ?',
      whereArgs: [groupId],
      orderBy: 'weekday, start_minute',
    );
    return rows.map(_slot).toList();
  }

  @override
  Future<void> saveExam(Exam exam) => _db.insert(
        'acad_exams',
        {
          'id': exam.id,
          'name': exam.name,
          'held_on': exam.heldOn.millisecondsSinceEpoch,
          'group_id': exam.groupId,
          'subjects': jsonEncode([
            for (final s in exam.subjects) {'name': s.name, 'full': s.fullMarks, 'pass': s.passMarks},
          ]),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<List<Exam>> getExams() async =>
      (await _db.query('acad_exams', orderBy: 'held_on DESC')).map(_exam).toList();

  @override
  Future<Exam?> getExam(String id) async {
    final rows = await _db.query('acad_exams', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _exam(rows.first);
  }

  @override
  Future<void> saveMarks(String examId, String personId, Map<String, double?> marks) =>
      _db.transaction((txn) async {
        for (final entry in marks.entries) {
          if (entry.value == null) {
            await txn.delete(
              'acad_marks',
              where: 'exam_id = ? AND person_id = ? AND subject = ?',
              whereArgs: [examId, personId, entry.key],
            );
          } else {
            await txn.insert(
              'acad_marks',
              {'exam_id': examId, 'person_id': personId, 'subject': entry.key, 'obtained': entry.value},
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      });

  @override
  Future<Map<String, Map<String, double>>> getMarks(String examId) async {
    final rows = await _db.query('acad_marks', where: 'exam_id = ?', whereArgs: [examId]);
    final result = <String, Map<String, double>>{};
    for (final row in rows) {
      result.putIfAbsent(row['person_id']! as String, () => {})[row['subject']! as String] =
          (row['obtained']! as num).toDouble();
    }
    return result;
  }

  @override
  Future<IssuedCertificate> issueCertificate({
    required String id,
    required String personId,
    required CertificateKind kind,
    required DateTime issuedOn,
    required String Function(String serial) compose,
  }) =>
      _db.transaction((txn) async {
        final rows = await txn.query(
          'acad_certificates',
          columns: ['serial'],
          where: 'serial LIKE ?',
          whereArgs: ['${issuedOn.year}/%'],
        );
        final serial = nextCertificateSerial(issuedOn.year, rows.map((r) => r['serial']! as String));
        final certificate = IssuedCertificate(
          id: id,
          personId: personId,
          kind: kind,
          serial: serial,
          issuedOn: issuedOn,
          text: compose(serial),
        );
        await txn.insert('acad_certificates', {
          'id': certificate.id,
          'person_id': certificate.personId,
          'kind': certificate.kind.name,
          'serial': certificate.serial,
          'issued_on': certificate.issuedOn.millisecondsSinceEpoch,
          'text': certificate.text,
        });
        return certificate;
      });

  @override
  Future<List<IssuedCertificate>> getCertificates({String? personId}) async {
    final rows = personId == null
        ? await _db.query('acad_certificates', orderBy: 'issued_on DESC, serial DESC')
        : await _db.query(
            'acad_certificates',
            where: 'person_id = ?',
            whereArgs: [personId],
            orderBy: 'issued_on DESC, serial DESC',
          );
    return rows.map(_certificate).toList();
  }
}
