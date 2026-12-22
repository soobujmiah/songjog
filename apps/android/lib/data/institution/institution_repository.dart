import 'package:sqflite/sqflite.dart';

import '../../domain/models/institution_records.dart';

/// Local persistence for institution workspaces.
///
/// People are archived, never deleted. Charges and collections are
/// append-only so balances always have an audit trail.
abstract interface class InstitutionRepository {
  Future<void> savePerson(Person person);
  Future<List<Person>> getPeople({bool includeArchived = false, String? groupId, String? programId});
  Future<Person?> getPerson(String id);
  Future<void> setPersonActive(String id, bool active);

  Future<void> saveGroup(PersonGroup group);
  Future<List<PersonGroup>> getGroups();

  Future<void> saveProgram(Program program);
  Future<List<Program>> getPrograms({bool includeInactive = false});

  /// Admits [personId] to [program]: records the program on the person and
  /// adds the program's fee schedule as dated charges, in one step.
  ///
  /// [describe] words each charge in the active UI language (charges are
  /// stored as written, so the purpose must already be localized).
  Future<void> admitToProgram(
    String personId,
    Program program,
    DateTime admittedOn, {
    required String Function(FeeInstallment item, int count) describe,
  });

  /// Records attendance for one day. Marking the same person again on the
  /// same day replaces that day's status (a correction), other days untouched.
  Future<void> saveAttendance(DateTime day, Map<String, AttendanceStatus> statuses);
  Future<Map<String, AttendanceStatus>> getAttendance(DateTime day);

  Future<void> addCharge(Charge charge);
  Future<void> addCollection(Collection collection);
  Future<PersonLedger> getLedger(String personId);
  Future<List<Collection>> getCollections({DateTime? from, DateTime? to});

  Future<void> saveAppointment(Appointment appointment);
  Future<List<Appointment>> getAppointments({DateTime? from, DateTime? to});

  /// Summary for dashboards. [day] selects the attendance and appointment
  /// day; [from]/[to] bound the collected amount.
  Future<InstitutionSummary> getSummary({
    required DateTime day,
    DateTime? from,
    DateTime? to,
  });
}

DateTime dayOf(DateTime value) => DateTime(value.year, value.month, value.day);

bool _within(DateTime value, DateTime? from, DateTime? to) {
  if (from != null && value.isBefore(from)) return false;
  if (to != null && !value.isBefore(to)) return false;
  return true;
}

InstitutionSummary _summarize({
  required List<Person> people,
  required int groups,
  required List<Charge> charges,
  required List<Collection> collections,
  required Map<String, AttendanceStatus> attendance,
  required List<Appointment> appointmentsToday,
  required DateTime now,
  DateTime? from,
  DateTime? to,
}) {
  final balances = <String, int>{};
  for (final charge in charges) {
    // Scheduled future installments are not yet outstanding.
    if (charge.dueAt != null && charge.dueAt!.isAfter(now)) continue;
    balances[charge.personId] = (balances[charge.personId] ?? 0) + charge.amountMinor;
  }
  for (final collection in collections) {
    balances[collection.personId] =
        (balances[collection.personId] ?? 0) - collection.amountMinor;
  }
  final outstanding = balances.values.where((b) => b > 0).fold(0, (s, b) => s + b);
  final collected = collections
      .where((c) => _within(c.createdAt, from, to))
      .fold(0, (s, c) => s + c.amountMinor);
  final present = attendance.values
      .where((s) => s == AttendanceStatus.present || s == AttendanceStatus.late)
      .length;
  return InstitutionSummary(
    activePeople: people.where((p) => p.active).length,
    groups: groups,
    collectedMinor: collected,
    outstandingMinor: outstanding,
    attendancePresent: present,
    attendanceMarked: attendance.length,
    appointmentsToday: appointmentsToday.length,
    appointmentsPending: appointmentsToday
        .where((a) => a.status == AppointmentStatus.scheduled)
        .length,
  );
}

class InMemoryInstitutionRepository implements InstitutionRepository {
  final Map<String, Person> _people = {};
  final Map<String, PersonGroup> _groups = {};
  final Map<String, Program> _programs = {};
  final Map<String, Map<String, AttendanceStatus>> _attendance = {};
  final List<Charge> _charges = [];
  final List<Collection> _collections = [];
  final Map<String, Appointment> _appointments = {};

  String _dayKey(DateTime day) => dayOf(day).toIso8601String();

  @override
  Future<void> savePerson(Person person) async => _people[person.id] = person;

  @override
  Future<List<Person>> getPeople({bool includeArchived = false, String? groupId, String? programId}) async {
    final list = _people.values
        .where((p) => includeArchived || p.active)
        .where((p) => groupId == null || p.groupId == groupId)
        .where((p) => programId == null || p.programId == programId)
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  @override
  Future<Person?> getPerson(String id) async => _people[id];

  @override
  Future<void> setPersonActive(String id, bool active) async {
    final person = _people[id];
    if (person != null) _people[id] = person.copyWith(active: active);
  }

  @override
  Future<void> saveGroup(PersonGroup group) async => _groups[group.id] = group;

  @override
  Future<List<PersonGroup>> getGroups() async => _groups.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  @override
  Future<void> saveProgram(Program program) async => _programs[program.id] = program;

  @override
  Future<List<Program>> getPrograms({bool includeInactive = false}) async => _programs.values
      .where((p) => includeInactive || p.active)
      .toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  @override
  Future<void> admitToProgram(
    String personId,
    Program program,
    DateTime admittedOn, {
    required String Function(FeeInstallment item, int count) describe,
  }) async {
    final person = _people[personId];
    if (person == null) throw StateError('Unknown person $personId');
    final charges = _scheduleCharges(personId, program, admittedOn, describe);
    for (final charge in charges) {
      if (_charges.any((c) => c.id == charge.id)) throw StateError('Duplicate charge ${charge.id}');
    }
    _charges.addAll(charges);
    _people[personId] = person.copyWith(programId: program.id);
  }

  @override
  Future<void> saveAttendance(DateTime day, Map<String, AttendanceStatus> statuses) async {
    final key = _dayKey(day);
    _attendance[key] = {...?_attendance[key], ...statuses};
  }

  @override
  Future<Map<String, AttendanceStatus>> getAttendance(DateTime day) async =>
      Map.of(_attendance[_dayKey(day)] ?? const {});

  @override
  Future<void> addCharge(Charge charge) async {
    if (_charges.any((c) => c.id == charge.id)) {
      throw StateError('Charge ${charge.id} already recorded');
    }
    _charges.add(charge);
  }

  @override
  Future<void> addCollection(Collection collection) async {
    if (_collections.any((c) => c.id == collection.id)) {
      throw StateError('Collection ${collection.id} already recorded');
    }
    _collections.add(collection);
  }

  @override
  Future<PersonLedger> getLedger(String personId) async => PersonLedger(
        charges: _charges.where((c) => c.personId == personId).toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
        collections: _collections.where((c) => c.personId == personId).toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
      );

  @override
  Future<List<Collection>> getCollections({DateTime? from, DateTime? to}) async =>
      _collections.where((c) => _within(c.createdAt, from, to)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<void> saveAppointment(Appointment appointment) async =>
      _appointments[appointment.id] = appointment;

  @override
  Future<List<Appointment>> getAppointments({DateTime? from, DateTime? to}) async =>
      _appointments.values.where((a) => _within(a.scheduledAt, from, to)).toList()
        ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

  @override
  Future<InstitutionSummary> getSummary({
    required DateTime day,
    DateTime? from,
    DateTime? to,
  }) async {
    final start = dayOf(day);
    final end = start.add(const Duration(days: 1));
    return _summarize(
      people: _people.values.toList(),
      groups: _groups.length,
      charges: _charges,
      collections: _collections,
      attendance: await getAttendance(start),
      appointmentsToday: await getAppointments(from: start, to: end),
      now: day,
      from: from,
      to: to,
    );
  }
}

List<Charge> _scheduleCharges(
  String personId,
  Program program,
  DateTime admittedOn,
  String Function(FeeInstallment item, int count) describe,
) {
  final stamp = DateTime.now().microsecondsSinceEpoch;
  final count = program.installments < 1 ? 1 : program.installments;
  return [
    for (final item in feeSchedule(program, admittedOn))
      Charge(
        id: 'charge-$personId-${program.id}-${item.number}-$stamp',
        personId: personId,
        amountMinor: item.amountMinor,
        purpose: describe(item, count),
        createdAt: admittedOn,
        dueAt: item.dueAt,
      ),
  ];
}

/// SQLite implementation sharing the app database (schema v4 tables are
/// created and migrated by `SqliteStore`).
class SqliteInstitutionRepository implements InstitutionRepository {
  SqliteInstitutionRepository(this._db);

  final Database _db;

  static Person _person(Map<String, Object?> row) => Person(
        id: row['id']! as String,
        name: row['name']! as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
        phone: row['phone'] as String?,
        guardianName: row['guardian_name'] as String?,
        groupId: row['group_id'] as String?,
        identifier: row['identifier'] as String?,
        note: row['note'] as String?,
        active: (row['active']! as int) == 1,
        programId: row['program_id'] as String?,
      );

  static Program _program(Map<String, Object?> row) => Program(
        id: row['id']! as String,
        name: row['name']! as String,
        durationMonths: row['duration_months']! as int,
        courseFeeMinor: row['course_fee_minor']! as int,
        installments: row['installments']! as int,
        admissionFeeMinor: row['admission_fee_minor']! as int,
        note: row['note'] as String?,
        active: (row['active']! as int) == 1,
      );

  static Charge _charge(Map<String, Object?> row) => Charge(
        id: row['id']! as String,
        personId: row['person_id']! as String,
        amountMinor: row['amount_minor']! as int,
        purpose: row['purpose']! as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
        dueAt: row['due_at'] == null ? null : DateTime.fromMillisecondsSinceEpoch(row['due_at']! as int),
      );

  static Collection _collection(Map<String, Object?> row) => Collection(
        id: row['id']! as String,
        personId: row['person_id']! as String,
        amountMinor: row['amount_minor']! as int,
        purpose: row['purpose']! as String,
        method: CollectionMethod.values.byName(row['method']! as String),
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
      );

  static Appointment _appointment(Map<String, Object?> row) => Appointment(
        id: row['id']! as String,
        personId: row['person_id']! as String,
        scheduledAt: DateTime.fromMillisecondsSinceEpoch(row['scheduled_at']! as int),
        status: AppointmentStatus.values.byName(row['status']! as String),
        note: row['note'] as String?,
      );

  static (String?, List<Object?>) _range(String column, DateTime? from, DateTime? to) {
    final clauses = <String>[];
    final args = <Object?>[];
    if (from != null) {
      clauses.add('$column >= ?');
      args.add(from.millisecondsSinceEpoch);
    }
    if (to != null) {
      clauses.add('$column < ?');
      args.add(to.millisecondsSinceEpoch);
    }
    return (clauses.isEmpty ? null : clauses.join(' AND '), args);
  }

  @override
  Future<void> savePerson(Person person) async {
    await _db.insert(
      'inst_people',
      {
        'id': person.id,
        'name': person.name,
        'created_at': person.createdAt.millisecondsSinceEpoch,
        'phone': person.phone,
        'guardian_name': person.guardianName,
        'group_id': person.groupId,
        'identifier': person.identifier,
        'note': person.note,
        'active': person.active ? 1 : 0,
        'program_id': person.programId,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<Person>> getPeople({bool includeArchived = false, String? groupId, String? programId}) async {
    final clauses = <String>[];
    final args = <Object?>[];
    if (!includeArchived) clauses.add('active = 1');
    if (groupId != null) {
      clauses.add('group_id = ?');
      args.add(groupId);
    }
    if (programId != null) {
      clauses.add('program_id = ?');
      args.add(programId);
    }
    final rows = await _db.query(
      'inst_people',
      where: clauses.isEmpty ? null : clauses.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(_person).toList();
  }

  @override
  Future<Person?> getPerson(String id) async {
    final rows = await _db.query('inst_people', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : _person(rows.first);
  }

  @override
  Future<void> setPersonActive(String id, bool active) async {
    await _db.update('inst_people', {'active': active ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> saveGroup(PersonGroup group) async {
    await _db.insert(
      'inst_groups',
      {'id': group.id, 'name': group.name, 'note': group.note},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<PersonGroup>> getGroups() async {
    final rows = await _db.query('inst_groups', orderBy: 'name COLLATE NOCASE ASC');
    return rows
        .map((row) => PersonGroup(
              id: row['id']! as String,
              name: row['name']! as String,
              note: row['note'] as String?,
            ))
        .toList();
  }

  @override
  Future<void> saveProgram(Program program) async {
    await _db.insert(
      'inst_programs',
      {
        'id': program.id,
        'name': program.name,
        'duration_months': program.durationMonths,
        'course_fee_minor': program.courseFeeMinor,
        'installments': program.installments,
        'admission_fee_minor': program.admissionFeeMinor,
        'note': program.note,
        'active': program.active ? 1 : 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<Program>> getPrograms({bool includeInactive = false}) async {
    final rows = await _db.query(
      'inst_programs',
      where: includeInactive ? null : 'active = 1',
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(_program).toList();
  }

  @override
  Future<void> admitToProgram(
    String personId,
    Program program,
    DateTime admittedOn, {
    required String Function(FeeInstallment item, int count) describe,
  }) async {
    final charges = _scheduleCharges(personId, program, admittedOn, describe);
    await _db.transaction((txn) async {
      final updated = await txn.update(
        'inst_people',
        {'program_id': program.id},
        where: 'id = ?',
        whereArgs: [personId],
      );
      if (updated != 1) throw StateError('Unknown person $personId');
      for (final charge in charges) {
        await txn.insert('inst_charges', _chargeRow(charge));
      }
    });
  }

  static Map<String, Object?> _chargeRow(Charge charge) => {
        'id': charge.id,
        'person_id': charge.personId,
        'amount_minor': charge.amountMinor,
        'purpose': charge.purpose,
        'created_at': charge.createdAt.millisecondsSinceEpoch,
        'due_at': charge.dueAt?.millisecondsSinceEpoch,
      };

  @override
  Future<void> saveAttendance(DateTime day, Map<String, AttendanceStatus> statuses) async {
    final dayMillis = dayOf(day).millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      for (final entry in statuses.entries) {
        await txn.insert(
          'inst_attendance',
          {
            'person_id': entry.key,
            'day': dayMillis,
            'status': entry.value.name,
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  @override
  Future<Map<String, AttendanceStatus>> getAttendance(DateTime day) async {
    final rows = await _db.query(
      'inst_attendance',
      where: 'day = ?',
      whereArgs: [dayOf(day).millisecondsSinceEpoch],
    );
    return {
      for (final row in rows)
        row['person_id']! as String: AttendanceStatus.values.byName(row['status']! as String),
    };
  }

  @override
  Future<void> addCharge(Charge charge) async {
    // Plain insert: a duplicate id fails instead of overwriting history.
    await _db.insert('inst_charges', _chargeRow(charge));
  }

  @override
  Future<void> addCollection(Collection collection) async {
    await _db.insert('inst_collections', {
      'id': collection.id,
      'person_id': collection.personId,
      'amount_minor': collection.amountMinor,
      'purpose': collection.purpose,
      'method': collection.method.name,
      'created_at': collection.createdAt.millisecondsSinceEpoch,
    });
  }

  @override
  Future<PersonLedger> getLedger(String personId) async {
    final charges = await _db.query('inst_charges',
        where: 'person_id = ?', whereArgs: [personId], orderBy: 'created_at ASC');
    final collections = await _db.query('inst_collections',
        where: 'person_id = ?', whereArgs: [personId], orderBy: 'created_at ASC');
    return PersonLedger(
      charges: charges.map(_charge).toList(),
      collections: collections.map(_collection).toList(),
    );
  }

  @override
  Future<List<Collection>> getCollections({DateTime? from, DateTime? to}) async {
    final (where, args) = _range('created_at', from, to);
    final rows = await _db.query('inst_collections',
        where: where, whereArgs: args.isEmpty ? null : args, orderBy: 'created_at DESC');
    return rows.map(_collection).toList();
  }

  @override
  Future<void> saveAppointment(Appointment appointment) async {
    await _db.insert(
      'inst_appointments',
      {
        'id': appointment.id,
        'person_id': appointment.personId,
        'scheduled_at': appointment.scheduledAt.millisecondsSinceEpoch,
        'status': appointment.status.name,
        'note': appointment.note,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<Appointment>> getAppointments({DateTime? from, DateTime? to}) async {
    final (where, args) = _range('scheduled_at', from, to);
    final rows = await _db.query('inst_appointments',
        where: where, whereArgs: args.isEmpty ? null : args, orderBy: 'scheduled_at ASC');
    return rows.map(_appointment).toList();
  }

  @override
  Future<InstitutionSummary> getSummary({
    required DateTime day,
    DateTime? from,
    DateTime? to,
  }) async {
    final start = dayOf(day);
    final end = start.add(const Duration(days: 1));
    final people = await getPeople(includeArchived: true);
    final groups = await getGroups();
    final charges = (await _db.query('inst_charges')).map(_charge).toList();
    final collections = (await _db.query('inst_collections')).map(_collection).toList();
    return _summarize(
      people: people,
      groups: groups.length,
      charges: charges,
      collections: collections,
      attendance: await getAttendance(start),
      appointmentsToday: await getAppointments(from: start, to: end),
      now: day,
      from: from,
      to: to,
    );
  }
}
