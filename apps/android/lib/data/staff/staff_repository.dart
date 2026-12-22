import 'package:sqflite/sqflite.dart';

import '../../domain/models/staff.dart';

/// Staff and their attendance (schema v9). Payments are not stored here:
/// they are expenses under the salary head, see [staffPaymentReference].
abstract interface class StaffRepository {
  Future<void> saveStaff(StaffMember member);
  Future<List<StaffMember>> getStaff({bool includeInactive = false});
  Future<StaffMember?> getStaffMember(String id);

  Future<void> markAttendance(StaffAttendance attendance);

  /// Attendance from [from] up to but not including [to].
  Future<List<StaffAttendance>> getAttendance({required DateTime from, required DateTime to, String? staffId});
}

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

int _dayKey(DateTime t) => t.year * 10000 + t.month * 100 + t.day;

DateTime _fromDayKey(int key) => DateTime(key ~/ 10000, (key ~/ 100) % 100, key % 100);

class InMemoryStaffRepository implements StaffRepository {
  final Map<String, StaffMember> _staff = {};
  final Map<String, StaffAttendance> _attendance = {};

  @override
  Future<void> saveStaff(StaffMember member) async => _staff[member.id] = member;

  @override
  Future<List<StaffMember>> getStaff({bool includeInactive = false}) async =>
      _staff.values.where((m) => includeInactive || m.active).toList()
        ..sort((a, b) => a.name.compareTo(b.name));

  @override
  Future<StaffMember?> getStaffMember(String id) async => _staff[id];

  @override
  Future<void> markAttendance(StaffAttendance attendance) async {
    final day = _day(attendance.day);
    _attendance['${attendance.staffId}|${_dayKey(day)}'] =
        StaffAttendance(staffId: attendance.staffId, day: day, status: attendance.status);
  }

  @override
  Future<List<StaffAttendance>> getAttendance({required DateTime from, required DateTime to, String? staffId}) async =>
      _attendance.values
          .where((a) => !a.day.isBefore(_day(from)) && a.day.isBefore(_day(to)))
          .where((a) => staffId == null || a.staffId == staffId)
          .toList()
        ..sort((a, b) => a.day.compareTo(b.day));
}

class SqliteStaffRepository implements StaffRepository {
  SqliteStaffRepository(this._db);

  final Database _db;

  /// Staff tables (schema v9). Additive only.
  static Future<void> createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE core_staff (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT,
        position TEXT,
        joined_on INTEGER NOT NULL,
        monthly_salary_minor INTEGER NOT NULL DEFAULT 0 CHECK (monthly_salary_minor >= 0),
        active INTEGER NOT NULL DEFAULT 1
      )
    ''');
    await db.execute('''
      CREATE TABLE core_staff_attendance (
        staff_id TEXT NOT NULL,
        day INTEGER NOT NULL,
        status TEXT NOT NULL,
        PRIMARY KEY (staff_id, day)
      )
    ''');
  }

  @override
  Future<void> saveStaff(StaffMember member) async {
    await _db.insert(
      'core_staff',
      {
        'id': member.id,
        'name': member.name,
        'phone': member.phone,
        'position': member.position,
        'joined_on': _dayKey(member.joinedOn),
        'monthly_salary_minor': member.monthlySalaryMinor,
        'active': member.active ? 1 : 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  StaffMember _member(Map<String, Object?> row) => StaffMember(
        id: row['id']! as String,
        name: row['name']! as String,
        phone: row['phone'] as String?,
        position: row['position'] as String?,
        joinedOn: _fromDayKey(row['joined_on']! as int),
        monthlySalaryMinor: row['monthly_salary_minor']! as int,
        active: (row['active']! as int) == 1,
      );

  @override
  Future<List<StaffMember>> getStaff({bool includeInactive = false}) async {
    final rows = await _db.query(
      'core_staff',
      where: includeInactive ? null : 'active = 1',
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(_member).toList();
  }

  @override
  Future<StaffMember?> getStaffMember(String id) async {
    final rows = await _db.query('core_staff', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _member(rows.first);
  }

  @override
  Future<void> markAttendance(StaffAttendance attendance) async {
    await _db.insert(
      'core_staff_attendance',
      {
        'staff_id': attendance.staffId,
        'day': _dayKey(attendance.day),
        'status': attendance.status.name,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<StaffAttendance>> getAttendance({required DateTime from, required DateTime to, String? staffId}) async {
    final rows = await _db.query(
      'core_staff_attendance',
      where: staffId == null ? 'day >= ? AND day < ?' : 'day >= ? AND day < ? AND staff_id = ?',
      whereArgs: [_dayKey(from), _dayKey(to), ?staffId],
      orderBy: 'day',
    );
    return rows
        .map((row) => StaffAttendance(
              staffId: row['staff_id']! as String,
              day: _fromDayKey(row['day']! as int),
              status: StaffAttendanceStatus.values.byName(row['status']! as String),
            ))
        .toList();
  }
}
