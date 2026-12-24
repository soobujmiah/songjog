import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/local/workspace_settings.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/domain/workspace/workspace_profile.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/common/ui_kit.dart';
import 'package:songjog/presentation/institution/institution_dashboard_page.dart';
import 'package:songjog/presentation/workspace/module_picker_screen.dart';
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

  late AppServices services;
  late InMemoryWorkspaceSettings settings;

  Future<void> build(WorkspaceKind kind, {List<WorkspaceModule>? picked}) async {
    final store = InMemoryStore();
    final repository = DefaultBusinessRepository(store);
    settings = InMemoryWorkspaceSettings(picked);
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
      settings: settings,
    );
    await store.saveBusinessProfile(BusinessProfile(
      id: 'p1',
      name: 'নিজের প্রতিষ্ঠান',
      workspaceKind: kind,
      businessType: BusinessType.other,
    ));
  }

  testWidgets('"other" asks which parts it needs before the first dashboard', (tester) async {
    await build(WorkspaceKind.business);
    await tester.pumpWidget(MaterialApp(home: WorkspaceShell(services: services, locale: locale)));
    await tester.pumpAndSettle();

    expect(find.byType(ModulePickerScreen), findsOneWidget);
    expect(find.text(t('modules_first_time')), findsOneWidget);

    await tester.scrollUntilVisible(find.byKey(const ValueKey('module_notices')), 200);
    await tester.ensureVisible(find.byKey(const ValueKey('module_notices')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('module_notices')));
    await tester.pump();
    final save = find.byKey(const Key('modules_save'));
    await tester.scrollUntilVisible(save, 200);
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(await settings.customModules(),
        [WorkspaceModule.sales, WorkspaceModule.products, WorkspaceModule.expenses, WorkspaceModule.notices]);
    expect(find.byType(InstitutionDashboardPage), findsOneWidget);
    expect(find.text(t('family_custom')), findsOneWidget);
    expect(find.widgetWithText(ActionTile, t('pos')), findsOneWidget);
    expect(find.widgetWithText(ActionTile, t('notices')), findsOneWidget);
    expect(find.widgetWithText(ActionTile, t('take_attendance')), findsNothing);
  });

  testWidgets('a saved setup opens straight to its dashboard and can be changed', (tester) async {
    await build(WorkspaceKind.institution, picked: const [WorkspaceModule.people, WorkspaceModule.attendance]);
    await tester.pumpWidget(MaterialApp(home: WorkspaceShell(services: services, locale: locale)));
    await tester.pumpAndSettle();

    expect(find.byType(ModulePickerScreen), findsNothing);
    expect(find.widgetWithText(ActionTile, t('take_attendance')), findsOneWidget);
    expect(find.widgetWithText(ActionTile, t('pos')), findsNothing);

    final customize = find.widgetWithText(ActionTile, t('modules_customize'));
    await tester.ensureVisible(customize);
    await tester.pumpAndSettle();
    await tester.tap(customize);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey('module_attendance')), 200);
    await tester.ensureVisible(find.byKey(const ValueKey('module_attendance')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('module_attendance')));
    await tester.scrollUntilVisible(find.byKey(const ValueKey('module_exams')), 200);
    await tester.ensureVisible(find.byKey(const ValueKey('module_exams')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('module_exams')));
    await tester.pump();
    final save = find.byKey(const Key('modules_save'));
    await tester.scrollUntilVisible(save, 200);
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(await settings.customModules(), [WorkspaceModule.people, WorkspaceModule.exams]);
    expect(find.widgetWithText(ActionTile, t('take_attendance')), findsNothing);
    expect(find.widgetWithText(ActionTile, t('exams_results')), findsOneWidget);
  });

  test('saved modules survive a restart and unknown names are ignored', () async {
    SharedPreferences.setMockInitialValues({
      'songjog_custom_modules': ['notices', 'somethingNew', 'sales'],
    });
    final prefs = PreferencesWorkspaceSettings();
    expect(await prefs.customModules(), [WorkspaceModule.notices, WorkspaceModule.sales]);
    await prefs.saveCustomModules(const [WorkspaceModule.exams]);
    expect(await PreferencesWorkspaceSettings().customModules(), [WorkspaceModule.exams]);
    await expectLater(prefs.saveCustomModules(const []), throwsArgumentError);
  });
}
