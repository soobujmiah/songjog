import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/data/local/sqlite_store.dart';
import 'package:songjog/data/staff/staff_repository.dart';
import 'package:songjog/domain/models/staff.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void _contract(String label, Future<(StaffRepository, Future<void> Function())> Function() create) {
  group(label, () {
    late StaffRepository repo;
    late Future<void> Function() dispose;

    setUp(() async {
      final created = await create();
      repo = created.$1;
      dispose = created.$2;
    });

    tearDown(() => dispose());

    test('saves staff, hides those who left unless asked, and edits in place', () async {
      final karim = StaffMember(
        id: 's1',
        name: 'করিম',
        joinedOn: DateTime(2026, 1, 5),
        position: 'বিক্রয়কর্মী',
        monthlySalaryMinor: 1200000,
      );
      await repo.saveStaff(karim);
      await repo.saveStaff(StaffMember(id: 's2', name: 'Asha', joinedOn: DateTime(2026, 3, 1), active: false));
      expect((await repo.getStaff()).map((m) => m.id), ['s1']);
      expect((await repo.getStaff(includeInactive: true)).length, 2);

      await repo.saveStaff(karim.copyWith(monthlySalaryMinor: 1500000));
      final loaded = await repo.getStaffMember('s1');
      expect(loaded?.monthlySalaryMinor, 1500000);
      expect(loaded?.position, 'বিক্রয়কর্মী');
      expect(loaded?.joinedOn, DateTime(2026, 1, 5));
    });

    test('one mark per person per day; a later mark replaces it', () async {
      await repo.markAttendance(
        StaffAttendance(staffId: 's1', day: DateTime(2026, 12, 1, 9), status: StaffAttendanceStatus.absent),
      );
      await repo.markAttendance(
        StaffAttendance(staffId: 's1', day: DateTime(2026, 12, 1, 18), status: StaffAttendanceStatus.present),
      );
      await repo.markAttendance(
        StaffAttendance(staffId: 's2', day: DateTime(2026, 12, 1), status: StaffAttendanceStatus.leave),
      );
      await repo.markAttendance(
        StaffAttendance(staffId: 's1', day: DateTime(2027, 1, 1), status: StaffAttendanceStatus.present),
      );
      final december = await repo.getAttendance(from: DateTime(2026, 12), to: DateTime(2027));
      expect(december.length, 2);
      final karim = await repo.getAttendance(from: DateTime(2026, 12), to: DateTime(2027), staffId: 's1');
      expect(karim.single.status, StaffAttendanceStatus.present);
      expect(karim.single.day, DateTime(2026, 12, 1));
    });
  });
}

void main() {
  sqfliteFfiInit();

  _contract('in-memory', () async => (InMemoryStaffRepository(), () async {}));

  _contract('sqlite', () async {
    final dir = await Directory.systemTemp.createTemp('songjog_staff_');
    final store = await SqliteStore.open(databasePath: '${dir.path}/songjog.db', factory: databaseFactoryFfiNoIsolate);
    return (
      SqliteStaffRepository(store.database),
      () async {
        await store.close();
        await dir.delete(recursive: true);
      },
    );
  });

  test('staff payment references round-trip and reject anything else', () {
    final ref = staffPaymentReference('s1', DateTime(2026, 3, 9), StaffPaymentKind.advance);
    expect(ref, 'staff:s1:2026-03:advance');
    final parsed = parseStaffPaymentReference(ref)!;
    expect(parsed.staffId, 's1');
    expect(parsed.month, DateTime(2026, 3));
    expect(parsed.kind, StaffPaymentKind.advance);
    for (final bad in [null, 'sale:1', 'staff:s1:2026-13:salary', 'staff:s1:2026-03:tip', 'staff:s1:2026']) {
      expect(parseStaffPaymentReference(bad), isNull, reason: bad);
    }
  });
}
