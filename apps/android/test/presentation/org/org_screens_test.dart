import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/models/institution_records.dart';
import 'package:songjog/domain/models/org_records.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/domain/services/accounts_report.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/common/ui_kit.dart';
import 'package:songjog/presentation/workspace/workspace_shell.dart';

class _FakeExportAdapter implements ExportFileAdapter {
  @override
  Future<String> save(ExportPayload payload) async => 'memory:/unused';

  @override
  Future<void> share(ExportPayload payload) async {}
}

class _NoShare implements ShareService {
  @override
  Future<bool> shareFile({required String path, required String mimeType, String? title}) async => true;
}

class _FixedReportSource implements DiagnosticReportSource {
  @override
  DiagnosticReport build() => DiagnosticReport(
        appVersion: '0.1.0',
        buildNumber: '1',
        platform: 'android',
        deviceModel: 'test-device',
        osVersion: '16',
        locale: 'bn',
        runtimeMode: 'test',
        events: const [],
      );
}

AppServices _services() {
  final store = InMemoryStore();
  final repository = DefaultBusinessRepository(store);
  return AppServices(
    store: store,
    repository: repository,
    onboarding: OnboardingService(repository),
    diagnostics: DiagnosticCollector(),
    exportService: DefaultExportService(store: store, reportSource: _FixedReportSource()),
    diagnosticsReportSource: _FixedReportSource(),
    shareService: _NoShare(),
    exportFileAdapter: () async => _FakeExportAdapter(),
    appVersionLabel: '0.1.0 (1)',
  );
}


Future<AppServices> _org(BusinessType type) async {
  final services = _services();
  await services.repository.saveProfile(BusinessProfile(
    id: 'p1',
    name: 'আলো ফাউন্ডেশন',
    workspaceKind: WorkspaceKind.institution,
    businessType: type,
  ));
  for (final (id, name) in [('m1', 'রহিম'), ('m2', 'করিম'), ('m3', 'সালমা')]) {
    await services.institution.savePerson(Person(id: id, name: name, createdAt: DateTime(2026, 1, 1), identifier: 'স-$id'));
  }
  return services;
}

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);

  setUp(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.implicitView!;
    view.physicalSize = const Size(1080, 4200);
    view.devicePixelRatio = 2;
    addTearDown(view.reset);
  });

  testWidgets('a nonprofit takes a donation for a project, spends from it and the accounts see both', (tester) async {
    final services = await _org(BusinessType.nonprofit);
    await tester.pumpWidget(MaterialApp(home: WorkspaceShell(services: services, locale: locale)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open_module_elections')), findsNothing, reason: 'elections are for associations');

    await tester.tap(find.byKey(const Key('open_module_projects')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('project_add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('org_field_name')), 'শীতবস্ত্র ২০২৬');
    await tester.enterText(find.byKey(const Key('org_field_goal_minor')), '50000');
    await tester.tap(find.byKey(const Key('org_form_save')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_module_donations')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('donation_add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('org_form_save')));
    await tester.pumpAndSettle();
    expect(find.text(t('org_field_needed')), findsNWidgets(2), reason: 'donor and amount are needed');
    await tester.enterText(find.byKey(const Key('org_field_name')), 'জনাব হাসান');
    await tester.enterText(find.byKey(const Key('org_field_amount_minor')), '১০০০০');
    await tester.tap(find.byKey(const Key('org_field_project_id')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('শীতবস্ত্র ২০২৬').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('org_form_save')));
    await tester.pumpAndSettle();
    expect(find.text(t('donation_saved')), findsOneWidget);
    expect(find.text(formatMoney(1000000, locale)), findsWidgets);

    final donation = (await services.org.all(kind: OrgKind.donation)).single;
    expect(donation.incomeMinor, 1000000);
    expect(donation.text('method'), 'cash');

    await tester.tap(find.byKey(Key('donation_${donation.id}')));
    await tester.pumpAndSettle();
    expect(find.text(t('donation_receipt')), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_module_projects')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('শীতবস্ত্র ২০২৬'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('project_spend')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('org_field_purpose')), 'কম্বল কেনা');
    await tester.enterText(find.byKey(const Key('org_field_amount_minor')), '4000');
    await tester.tap(find.byKey(const Key('org_form_save')));
    await tester.pumpAndSettle();
    expect(find.text(formatMoney(600000, locale)), findsOneWidget, reason: 'balance 10000 - 4000');

    final now = DateTime.now();
    final report = await services.accounts.report(PeriodRange(ReportPeriod.month, DateTime(now.year, now.month), DateTime(now.year, now.month + 1)));
    expect(report.incomeBySource[IncomeSource.donations], 1000000);
    expect(report.expensesByHead[ExpenseHeads.projectSpending], 400000);
    expect((await services.changeLog.entries(entity: 'org_donation')), hasLength(1));
  });

  testWidgets('an association records an election, publishes it, and the winners form the committee', (tester) async {
    final services = await _org(BusinessType.association);
    await tester.pumpWidget(MaterialApp(home: WorkspaceShell(services: services, locale: locale)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open_module_donations')), findsNothing);

    await tester.tap(find.byKey(const Key('open_module_elections')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('election_add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('org_field_title')), 'বার্ষিক নির্বাচন ২০২৬');
    await tester.tap(find.byKey(const Key('org_field_on')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('org_field_posts')), 'সভাপতি\nসাধারণ সম্পাদক');
    await tester.tap(find.byKey(const Key('org_form_save')));
    await tester.pumpAndSettle();
    final election = (await services.org.all(kind: OrgKind.election)).single;
    await tester.tap(find.byKey(Key('election_${election.id}')));
    await tester.pumpAndSettle();

    Future<void> candidate(int post, String member) async {
      await tester.tap(find.byKey(Key('election_add_candidate_$post')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('org_field_person_id')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(member).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('org_form_save')));
      await tester.pumpAndSettle();
    }

    Future<void> votes(int post, int candidate, String count) async {
      await tester.tap(find.byKey(Key('election_candidate_${post}_$candidate')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('org_field_votes')), count);
      await tester.tap(find.byKey(const Key('org_form_save')));
      await tester.pumpAndSettle();
    }

    await candidate(0, 'রহিম (স-m1)');
    await candidate(0, 'করিম (স-m2)');
    await candidate(1, 'সালমা (স-m3)');
    await votes(0, 0, '42');
    await votes(0, 1, '57');
    await votes(1, 0, '80');
    await tester.tap(find.byKey(const Key('election_publish')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('election_publish_yes')));
    await tester.pumpAndSettle();
    expect(find.text(t('election_locked')), findsOneWidget);
    expect(find.byKey(const Key('election_publish')), findsNothing);

    final committee = currentCommittee(await services.org.all(kind: OrgKind.committeePost), DateTime.now().add(const Duration(days: 1)))
        .map((p) => '${p.text('post')}: ${p.text('name')}')
        .toSet();
    expect(committee, {'সভাপতি: করিম', 'সাধারণ সম্পাদক: সালমা'});
  });

  testWidgets('a meeting keeps attendance and minutes; a member gets a card', (tester) async {
    final services = await _org(BusinessType.association);
    await tester.pumpWidget(MaterialApp(home: WorkspaceShell(services: services, locale: locale)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open_module_meetings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('meeting_add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('org_field_title')), 'কার্যনির্বাহী সভা');
    await tester.tap(find.byKey(const Key('org_field_on')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('org_form_save')));
    await tester.pumpAndSettle();
    final meeting = (await services.org.all(kind: OrgKind.meeting)).single;
    await tester.tap(find.byKey(Key('meeting_${meeting.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('meeting_present_m1')));
    await tester.tap(find.byKey(const Key('meeting_present_m3')));
    await tester.enterText(find.byKey(const Key('meeting_minutes')), 'বার্ষিক বনভোজন নিয়ে আলোচনা হয়।');
    await tester.enterText(find.byKey(const Key('meeting_decisions')), 'বনভোজন ১০ জানুয়ারি\nচাঁদা ৫০০ টাকা');
    await tester.tap(find.byKey(const Key('meeting_save')));
    await tester.pumpAndSettle();
    final saved = (await services.org.byId(meeting.id))!;
    expect(saved.ids('present').toSet(), {'m1', 'm3'});
    expect(saved.text('decisions'), contains('চাঁদা'));
    await tester.tap(find.byKey(const Key('meeting_print_minutes')));
    await tester.pumpAndSettle();
    expect(find.text('২. চাঁদা ৫০০ টাকা'), findsOneWidget);
  });
}
