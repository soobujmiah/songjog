import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/data/institution/academic_repository.dart';
import 'package:songjog/data/institution/institution_repository.dart';
import 'package:songjog/data/local/sqlite_store.dart';
import 'package:songjog/domain/models/academic_records.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/models/institution_records.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Person _person(String id, String name, {String? groupId}) =>
    Person(id: id, name: name, createdAt: DateTime(2026, 12, 1), groupId: groupId);

void _contract(String label, Future<(InstitutionRepository, Future<void> Function())> Function() create) {
  group(label, () {
    late InstitutionRepository repo;
    late Future<void> Function() dispose;

    setUp(() async {
      final created = await create();
      repo = created.$1;
      dispose = created.$2;
    });

    tearDown(() => dispose());

    test('archived people leave active lists but stay readable', () async {
      await repo.savePerson(_person('a', 'Rahim'));
      await repo.savePerson(_person('b', 'Karim'));
      await repo.setPersonActive('a', false);
      expect((await repo.getPeople()).map((p) => p.id), ['b']);
      expect((await repo.getPeople(includeArchived: true)).length, 2);
      expect((await repo.getPerson('a'))!.active, isFalse);
    });

    test('people can be filtered by group', () async {
      await repo.saveGroup(const PersonGroup(id: 'g1', name: 'Class 6'));
      await repo.savePerson(_person('a', 'Rahim', groupId: 'g1'));
      await repo.savePerson(_person('b', 'Karim'));
      expect((await repo.getPeople(groupId: 'g1')).map((p) => p.id), ['a']);
      expect((await repo.getGroups()).single.name, 'Class 6');
    });

    test('attendance correction replaces only that day', () async {
      final day1 = DateTime(2026, 12, 20, 9);
      final day2 = DateTime(2026, 12, 21, 15);
      await repo.saveAttendance(day1, {'a': AttendanceStatus.absent, 'b': AttendanceStatus.present});
      await repo.saveAttendance(day2, {'a': AttendanceStatus.present});
      await repo.saveAttendance(DateTime(2026, 12, 20, 18), {'a': AttendanceStatus.late});
      expect(await repo.getAttendance(day1), {'a': AttendanceStatus.late, 'b': AttendanceStatus.present});
      expect(await repo.getAttendance(day2), {'a': AttendanceStatus.present});
    });

    test('ledger balance counts charges, collections and corrections in poisha', () async {
      await repo.savePerson(_person('a', 'Rahim'));
      await repo.addCharge(Charge(id: 'c1', personId: 'a', amountMinor: 150000, purpose: 'Tuition', createdAt: DateTime(2026, 12, 1)));
      await repo.addCharge(Charge(id: 'c2', personId: 'a', amountMinor: -20000, purpose: 'Waiver', createdAt: DateTime(2026, 12, 2)));
      await repo.addCollection(Collection(id: 'p1', personId: 'a', amountMinor: 100000, purpose: 'Tuition', method: CollectionMethod.cash, createdAt: DateTime(2026, 12, 3)));
      final ledger = await repo.getLedger('a');
      expect(ledger.chargedMinor, 130000);
      expect(ledger.collectedMinor, 100000);
      expect(ledger.balanceMinor, 30000);
    });

    test('a collection id cannot be overwritten', () async {
      final entry = Collection(id: 'p1', personId: 'a', amountMinor: 100, purpose: 'x', method: CollectionMethod.cash, createdAt: DateTime(2026, 12, 3));
      await repo.addCollection(entry);
      await expectLater(repo.addCollection(entry), throwsA(anything));
      expect((await repo.getLedger('a')).collectedMinor, 100);
    });

    test('admitting to a program schedules its fees; only due installments count', () async {
      const program = Program(
        id: 'cp',
        name: 'Community Paramedic',
        durationMonths: 24,
        courseFeeMinor: 2400000,
        installments: 24,
        admissionFeeMinor: 500000,
      );
      await repo.saveProgram(program);
      await repo.savePerson(_person('a', 'Rahim'));
      await repo.admitToProgram('a', program, DateTime(2026, 1, 15),
          describe: (item, count) => item.number == 0 ? 'Admission' : 'Installment ${item.number}/$count');

      expect((await repo.getPerson('a'))!.programId, 'cp');
      expect((await repo.getPeople(programId: 'cp')).single.id, 'a');
      expect((await repo.getPrograms()).single.name, 'Community Paramedic');

      final ledger = await repo.getLedger('a');
      expect(ledger.charges, hasLength(25));
      expect(ledger.chargedMinor, 2900000);
      // On 2026-03-20: admission + Jan, Feb, Mar installments are due.
      final now = DateTime(2026, 3, 20);
      expect(ledger.dueNowMinor(now), 500000 + 3 * 100000);
      expect(ledger.upcomingMinor(now), 21 * 100000);

      final summary = await repo.getSummary(day: now);
      expect(summary.outstandingMinor, 800000);
    });

    test('summary reports people, attendance, collections, dues and appointments', () async {
      final today = DateTime(2026, 12, 22, 11);
      await repo.saveGroup(const PersonGroup(id: 'g1', name: 'Batch A'));
      await repo.savePerson(_person('a', 'Rahim'));
      await repo.savePerson(_person('b', 'Karim'));
      await repo.savePerson(_person('c', 'Old'));
      await repo.setPersonActive('c', false);
      await repo.saveAttendance(today, {'a': AttendanceStatus.present, 'b': AttendanceStatus.absent});
      await repo.addCharge(Charge(id: 'c1', personId: 'a', amountMinor: 50000, purpose: 'Fee', createdAt: DateTime(2026, 11, 1)));
      await repo.addCharge(Charge(id: 'c2', personId: 'b', amountMinor: 50000, purpose: 'Fee', createdAt: DateTime(2026, 11, 1)));
      await repo.addCollection(Collection(id: 'p1', personId: 'a', amountMinor: 70000, purpose: 'Fee', method: CollectionMethod.cash, createdAt: DateTime(2026, 12, 5)));
      await repo.addCollection(Collection(id: 'p2', personId: 'b', amountMinor: 10000, purpose: 'Fee', method: CollectionMethod.cash, createdAt: DateTime(2026, 11, 20)));
      await repo.saveAppointment(Appointment(id: 'ap1', personId: 'a', scheduledAt: DateTime(2026, 12, 22, 10), status: AppointmentStatus.completed));
      await repo.saveAppointment(Appointment(id: 'ap2', personId: 'b', scheduledAt: DateTime(2026, 12, 22, 16), status: AppointmentStatus.scheduled));
      await repo.saveAppointment(Appointment(id: 'ap3', personId: 'b', scheduledAt: DateTime(2026, 12, 23, 9), status: AppointmentStatus.scheduled));

      final s = await repo.getSummary(day: today, from: DateTime(2026, 12));
      expect(s.activePeople, 2);
      expect(s.groups, 1);
      expect(s.attendancePresent, 1);
      expect(s.attendanceMarked, 2);
      expect(s.collectedMinor, 70000);
      // Rahim paid 20000 in advance; that does not cancel Karim's 40000 due.
      expect(s.outstandingMinor, 40000);
      expect(s.appointmentsToday, 2);
      expect(s.appointmentsPending, 1);
    });
  });
}

void main() {
  sqfliteFfiInit();

  _contract('in-memory', () async => (InMemoryInstitutionRepository(), () async {}));

  _contract('sqlite', () async {
    final dir = await Directory.systemTemp.createTemp('songjog_inst_');
    final store = await SqliteStore.open(
      databasePath: '${dir.path}/songjog.db',
      factory: databaseFactoryFfiNoIsolate,
    );
    return (
      SqliteInstitutionRepository(store.database),
      () async {
        await store.close();
        await dir.delete(recursive: true);
      },
    );
  });

  test('upgrading a v3 database adds institution tables and keeps business data', () async {
    final dir = await Directory.systemTemp.createTemp('songjog_v3_');
    final path = '${dir.path}/songjog.db';
    try {
      final legacy = await databaseFactoryFfiNoIsolate.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: (db, _) async {
            await db.execute('CREATE TABLE business_profile (id TEXT PRIMARY KEY, name TEXT NOT NULL, '
                'workspace_kind TEXT NOT NULL, business_type TEXT NOT NULL, subtype TEXT, phone TEXT, address TEXT)');
            await db.execute('CREATE TABLE transactions (id TEXT PRIMARY KEY, type TEXT NOT NULL, created_at INTEGER NOT NULL, '
                'customer_id TEXT, reference TEXT, note TEXT, payment_status TEXT NOT NULL, payment_method TEXT, '
                "paid_minor INTEGER NOT NULL, currency_code TEXT NOT NULL DEFAULT 'BDT')");
            await db.execute('CREATE TABLE transaction_lines (id TEXT PRIMARY KEY, transaction_id TEXT NOT NULL, '
                'description TEXT NOT NULL, quantity REAL NOT NULL, selling_price_minor INTEGER NOT NULL, actual_cost_minor INTEGER)');
            await db.execute('CREATE TABLE customers (id TEXT PRIMARY KEY, name TEXT NOT NULL, phone TEXT)');
            await db.execute('CREATE TABLE products (id TEXT PRIMARY KEY, name TEXT NOT NULL, '
                'selling_price_minor INTEGER NOT NULL, cost_price_minor INTEGER, category TEXT)');
            await db.insert('business_profile', {
              'id': 'school-1',
              'name': 'Existing school',
              'workspace_kind': 'institution',
              'business_type': 'school',
            });
          },
        ),
      );
      await legacy.close();

      final store = await SqliteStore.open(databasePath: path, factory: databaseFactoryFfiNoIsolate);
      try {
        expect((await store.loadBusinessProfile())!.businessType, BusinessType.school);
        expect(await store.database.getVersion(), SqliteStore.databaseVersion);
        final repo = SqliteInstitutionRepository(store.database);
        await repo.savePerson(_person('a', 'Rahim'));
        expect((await repo.getPeople()).single.name, 'Rahim');
        // Schema v5 school records exist after the upgrade too.
        final academic = SqliteAcademicRepository(store.database);
        await academic.saveNotice(Notice(id: 'n1', title: 'Holiday', body: 'Closed', publishedAt: DateTime(2026, 12, 20)));
        expect((await academic.getNotices()).single.title, 'Holiday');
      } finally {
        await store.close();
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
