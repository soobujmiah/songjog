import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/data/local/sqlite_store.dart';
import 'package:songjog/data/loyalty/loyalty_repository.dart';
import 'package:songjog/data/organization/org_repository.dart';
import 'package:songjog/domain/models/loyalty.dart';
import 'package:songjog/domain/models/org_records.dart';
import 'package:songjog/domain/services/accounts_report.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

OrgRecord _r(String id, OrgKind kind, Map<String, Object?> data, {DateTime? at}) =>
    OrgRecord(id: id, kind: kind, at: at ?? DateTime(2026, 12, 10), data: data);

void main() {
  test('project totals, election winners and the current committee', () {
    final records = [
      _r('d1', OrgKind.donation, {'name': 'ক', 'amount_minor': 500000, 'project_id': 'p1'}),
      _r('d2', OrgKind.donation, {'name': 'খ', 'amount_minor': 100000}),
      _r('s1', OrgKind.projectSpend, {'project_id': 'p1', 'purpose': 'চাল', 'amount_minor': 200000}),
      _r('h1', OrgKind.help, {'project_id': 'p1', 'beneficiary_id': 'b1', 'what': 'কম্বল', 'amount_minor': 0}),
      _r('h2', OrgKind.help, {'project_id': 'p1', 'beneficiary_id': 'b1', 'what': 'নগদ', 'amount_minor': 50000}),
      _r('h3', OrgKind.help, {'project_id': 'p1', 'beneficiary_id': 'b2', 'what': 'ওষুধ'}),
    ];
    final totals = projectTotals('p1', records);
    expect(totals.raisedMinor, 500000);
    expect(totals.spentMinor, 250000);
    expect(totals.balanceMinor, 250000);
    expect(totals.helped, 2);

    expect(const ElectionPost(post: 'সভাপতি', candidates: [Candidate(name: 'ক', votes: 40), Candidate(name: 'খ', votes: 55)]).winner?.name, 'খ');
    expect(const ElectionPost(post: 'সম্পাদক', candidates: [Candidate(name: 'ক', votes: 10), Candidate(name: 'খ', votes: 10)]).winner, isNull);
    expect(const ElectionPost(post: 'কোষাধ্যক্ষ', candidates: [Candidate(name: 'ক')]).winner, isNull);

    final posts = [
      _r('c1', OrgKind.committeePost, {'post': 'সভাপতি', 'from_on': '2025-01-01', 'to_on': '2026-06-30'}),
      _r('c2', OrgKind.committeePost, {'post': 'সভাপতি', 'from_on': '2026-07-01'}),
    ];
    expect(currentCommittee(posts, DateTime(2026, 12, 23)).map((p) => p.id), ['c2']);
    expect(currentCommittee(posts, DateTime(2026, 6, 30)).map((p) => p.id), ['c1']);
  });

  test('donations and event fees count as income; project spending and cash help as expenses', () {
    final range = PeriodRange(ReportPeriod.month, DateTime(2026, 12), DateTime(2027, 1));
    final report = buildAccountsReport(
      entriesFromOrgRecords([
        _r('d1', OrgKind.donation, {'amount_minor': 300000}),
        _r('e1', OrgKind.registration, {'amount_minor': 20000}),
        _r('s1', OrgKind.projectSpend, {'amount_minor': 100000}),
        _r('h1', OrgKind.help, {'amount_minor': 5000}),
        _r('h2', OrgKind.help, {'what': 'কম্বল'}),
        _r('m1', OrgKind.meeting, {'title': 'সভা'}),
      ]),
      range,
    );
    expect(report.incomeBySource[IncomeSource.donations], 300000);
    expect(report.incomeBySource[IncomeSource.eventFees], 20000);
    expect(report.expensesByHead[ExpenseHeads.projectSpending], 100000);
    expect(report.expensesByHead[ExpenseHeads.beneficiaryHelp], 5000);
    expect(report.netMinor, 215000);
  });

  test('the database keeps organization records and points across reopening, and an old database gains the tables', () async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('songjog_org_');
    addTearDown(() => dir.delete(recursive: true));
    Future<SqliteStore> open() => SqliteStore.open(databasePath: '${dir.path}/s.db', factory: databaseFactoryFfiNoIsolate);

    var store = await open();
    expect(SqliteStore.databaseVersion, 14);
    await SqliteOrgRepository(store.database).save(_r('d1', OrgKind.donation, {'name': 'করিম', 'amount_minor': 1000}));
    await SqliteOrgRepository(store.database).save(_r('m1', OrgKind.meeting, {'title': 'সভা', 'present': ['p1', 'p2']}));
    await SqliteLoyaltyRepository(store.database)
        .add(LoyaltyEntry(id: 'earn:1', customerId: 'c1', points: 5, at: DateTime(2026, 12, 1)));
    await SqliteLoyaltyRepository(store.database)
        .add(LoyaltyEntry(id: 'earn:1', customerId: 'c1', points: 5, at: DateTime(2026, 12, 1)));
    await store.database.close();

    store = await open();
    final org = SqliteOrgRepository(store.database);
    expect((await org.all(kind: OrgKind.donation)).single.text('name'), 'করিম');
    expect((await org.byId('m1'))!.ids('present'), ['p1', 'p2']);
    final archived = (await org.byId('m1'))!.copyWith(archived: true);
    await org.save(archived);
    expect(await org.all(kind: OrgKind.meeting), isEmpty);
    expect(await org.all(kind: OrgKind.meeting, includeArchived: true), hasLength(1));
    expect(await SqliteLoyaltyRepository(store.database).balance('c1'), 5, reason: 'the same entry twice counts once');
    await store.database.close();
  });
}
