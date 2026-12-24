import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/institution/institution_repository.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/models/institution_records.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/domain/workspace/workspace_profile.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/common/ui_kit.dart';
import 'package:songjog/presentation/institution/attendance_screen.dart';
import 'package:songjog/presentation/institution/institution_dashboard_page.dart';
import 'package:songjog/presentation/institution/person_detail_screen.dart';
import 'package:songjog/presentation/workspace/workspace_home_page.dart';
import 'package:songjog/presentation/workspace/workspace_shell.dart';

class _FakeExportAdapter implements ExportFileAdapter {
  @override
  Future<String> save(ExportPayload payload) async => 'memory:/unused';

  @override
  Future<void> share(ExportPayload payload) async {}
}

class _NoopShareService implements ShareService {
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

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);

  late InMemoryStore store;
  late InMemoryInstitutionRepository institution;
  late AppServices services;

  Future<void> build(BusinessType type, {WorkspaceKind kind = WorkspaceKind.institution}) async {
    store = InMemoryStore();
    institution = InMemoryInstitutionRepository();
    final repository = DefaultBusinessRepository(store);
    services = AppServices(
      store: store,
      repository: repository,
      onboarding: OnboardingService(repository),
      diagnostics: DiagnosticCollector(),
      exportService: DefaultExportService(store: store, reportSource: _FixedReportSource()),
      diagnosticsReportSource: _FixedReportSource(),
      shareService: _NoopShareService(),
      exportFileAdapter: () async => _FakeExportAdapter(),
      appVersionLabel: '0.1.0 (1)',
      institution: institution,
    );
    await store.saveBusinessProfile(BusinessProfile(
      id: 'p1',
      name: 'Demo Workspace',
      workspaceKind: kind,
      businessType: type,
    ));
  }

  Future<void> pumpShell(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: WorkspaceShell(services: services, locale: locale)));
    await tester.pumpAndSettle();
  }

  testWidgets('a school gets the education dashboard, not the shop dashboard', (tester) async {
    await build(BusinessType.school);
    await pumpShell(tester);

    expect(find.byType(InstitutionDashboardPage), findsOneWidget);
    expect(find.byType(WorkspaceHomePage), findsNothing);
    expect(find.text(t('family_education')), findsOneWidget);
    expect(find.widgetWithText(ActionTile, t('take_attendance')), findsOneWidget);
    expect(find.widgetWithText(ActionTile, t('people_student')), findsOneWidget);
    expect(find.text(t('new_sale')), findsNothing);
    expect(find.text(t('appointments')), findsNothing);
  });

  testWidgets('a shop keeps the sales dashboard', (tester) async {
    await build(BusinessType.retail, kind: WorkspaceKind.business);
    await pumpShell(tester);

    expect(find.byType(WorkspaceHomePage), findsOneWidget);
    expect(find.byType(InstitutionDashboardPage), findsNothing);
  });

  testWidgets('a healthcare institution gets patients and appointments', (tester) async {
    await build(BusinessType.healthcareInstitution);
    await pumpShell(tester);

    expect(find.text(t('family_healthcare')), findsOneWidget);
    expect(find.widgetWithText(ActionTile, t('appointments')), findsOneWidget);
    expect(find.widgetWithText(ActionTile, t('people_patient')), findsOneWidget);
    expect(find.widgetWithText(ActionTile, t('take_attendance')), findsNothing);
    expect(find.widgetWithText(ActionTile, t('prescriptions')), findsOneWidget);
    expect(find.widgetWithText(ActionTile, t('medicine_store')), findsOneWidget);
    expect(find.widgetWithText(ActionTile, t('exams_results')), findsNothing);
  });

  testWidgets('an association gets members and dues', (tester) async {
    await build(BusinessType.association);
    await pumpShell(tester);

    expect(find.text(t('family_organization')), findsOneWidget);
    expect(find.widgetWithText(ActionTile, t('people_member')), findsOneWidget);
    expect(find.widgetWithText(ActionTile, t('collect_member')), findsOneWidget);
  });

  testWidgets('adding a student from the dashboard shows them in the list', (tester) async {
    await build(BusinessType.coaching);
    await pumpShell(tester);

    await tester.tap(find.widgetWithText(ActionTile, t('people_student')));
    await tester.pumpAndSettle();
    expect(find.text(t('no_people_student')), findsOneWidget);

    await tester.tap(find.text(t('add_student')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Rahim');
    await tester.pump();
    final save = find.widgetWithText(FilledButton, t('save'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.text('Rahim'), findsOneWidget);
    expect((await institution.getPeople()).single.name, 'Rahim');
  });

  testWidgets('collecting a fee reduces the balance due', (tester) async {
    await build(BusinessType.school);
    await institution.savePerson(Person(id: 's1', name: 'Rahim', createdAt: DateTime(2026, 12, 1)));
    await institution.addCharge(
      Charge(id: 'c1', personId: 's1', amountMinor: 150000, purpose: 'Tuition', createdAt: DateTime(2026, 12, 1)),
    );

    await tester.pumpWidget(MaterialApp(
      home: PersonDetailScreen(
        services: services,
        workspace: WorkspaceProfileRegistry.education,
        personId: 's1',
        locale: locale,
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text(formatMoney(150000, locale)), findsWidgets);

    await tester.tap(find.widgetWithText(FilledButton, t('collect_student')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '500');
    await tester.pump();
    await tester.ensureVisible(find.widgetWithText(FilledButton, t('save')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, t('save')));
    await tester.pumpAndSettle();

    expect((await institution.getLedger('s1')).balanceMinor, 100000);
    expect(find.text(formatMoney(100000, locale)), findsOneWidget);
    expect(find.text(t('collection_saved')), findsOneWidget);
  });

  testWidgets('marking everyone present saves the day', (tester) async {
    await build(BusinessType.school);
    await institution.savePerson(Person(id: 'a', name: 'Rahim', createdAt: DateTime(2026, 12, 1)));
    await institution.savePerson(Person(id: 'b', name: 'Karim', createdAt: DateTime(2026, 12, 1)));
    final day = DateTime(2026, 12, 22);

    await tester.pumpWidget(MaterialApp(
      home: AttendanceScreen(
        services: services,
        workspace: WorkspaceProfileRegistry.education,
        locale: locale,
        initialDay: day,
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text(t('mark_all_present')));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, t('save_attendance')));
    await tester.pumpAndSettle();

    expect(await institution.getAttendance(day), {
      'a': AttendanceStatus.present,
      'b': AttendanceStatus.present,
    });
    expect(find.text(t('attendance_saved')), findsOneWidget);
  });

  testWidgets('a student is edited, the change shows in their history, and a fee receipt opens', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await build(BusinessType.school);
    await institution.savePerson(Person(id: 's1', name: 'Rahim', createdAt: DateTime(2026, 12, 1), identifier: '7'));
    await institution.addCollection(Collection(
      id: 'col1',
      personId: 's1',
      amountMinor: 50000,
      purpose: 'Tuition',
      method: CollectionMethod.cash,
      createdAt: DateTime(2026, 12, 2),
    ));

    await tester.pumpWidget(MaterialApp(
      home: PersonDetailScreen(
        services: services,
        workspace: WorkspaceProfileRegistry.education,
        personId: 's1',
        locale: locale,
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('person_edit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('person_form_name')), 'Rahim Uddin');
    await tester.enterText(find.byKey(const Key('person_form_identifier')), '12');
    await tester.tap(find.byKey(const Key('person_form_save')));
    await tester.pumpAndSettle();

    final saved = await institution.getPerson('s1');
    expect(saved!.name, 'Rahim Uddin');
    expect(saved.identifier, '12');
    expect(saved.createdAt, DateTime(2026, 12, 1));
    expect(find.text('Rahim Uddin'), findsWidgets);

    await tester.tap(find.byKey(const Key('person_history')));
    await tester.pumpAndSettle();
    expect(find.text(t('change_edited')), findsOneWidget);
    expect(find.text('${t('person_name')}: Rahim → Rahim Uddin'), findsOneWidget);
    expect(find.text('${t('identifier_student')}: 7 → 12'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tuition'));
    await tester.pumpAndSettle();
    // The title shows in the app bar and on the page itself.
    expect(find.text(t('money_receipt')), findsNWidgets(2));
    expect(find.textContaining('Rahim Uddin'), findsWidgets);
  });
}
