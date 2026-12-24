import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/application/security/app_lock.dart';
import 'package:songjog/presentation/security/lock_screen.dart';
import 'package:songjog/presentation/settings/settings_screen.dart';

class _FakeExportAdapter implements ExportFileAdapter {
  @override
  Future<String> save(ExportPayload payload) async => 'memory:/unused';

  @override
  Future<void> share(ExportPayload payload) async {}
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

class _FakeAuth implements DeviceAuth {
  bool pass = true;

  @override
  Future<bool> available() async => true;

  @override
  Future<bool> confirm(String reason) async => pass;
}

class _NoShare implements ShareService {
  @override
  Future<bool> shareFile({required String path, required String mimeType, String? title}) async => true;
}

const _school = BusinessProfile(
  id: 'p1',
  name: 'আলোর পাঠশালা',
  workspaceKind: WorkspaceKind.institution,
  businessType: BusinessType.school,
);

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);

  late AppServices services;
  late _FakeAuth auth;

  setUp(() async {
    final store = InMemoryStore();
    final repository = DefaultBusinessRepository(store);
    auth = _FakeAuth();
    services = AppServices(
      store: store,
      repository: repository,
      onboarding: OnboardingService(repository),
      diagnostics: DiagnosticCollector(),
      exportService: DefaultExportService(store: store, reportSource: _FixedReportSource()),
      diagnosticsReportSource: _FixedReportSource(),
      shareService: _NoShare(),
      exportFileAdapter: () async => _FakeExportAdapter(),
      appVersionLabel: '0.1.0 (1)',
      appLock: AppLock(auth: auth, storage: MemoryLockFlagStorage()),
    );
    await repository.saveProfile(_school);
  });

  tearDown(() => AppText.setOverrides(const {}));

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: SettingsScreen(services: services, locale: locale)));
    await tester.pumpAndSettle();
  }

  testWidgets('settings are grouped into account, organization and app', (tester) async {
    await open(tester);
    expect(find.text(t('settings_account')), findsOneWidget);
    expect(find.text(t('settings_organization')), findsOneWidget);
    expect(find.text(t('settings_app')), findsOneWidget);
    expect(find.text(t('online_account_offline')), findsOneWidget);
    expect(find.byKey(const Key('open_org_info')), findsOneWidget);
    expect(find.byKey(const Key('open_rename_terms')), findsOneWidget);
    expect(find.byKey(const Key('open_document_style')), findsOneWidget);
    expect(find.byKey(const Key('settings_sign_out')), findsNothing);
  });

  testWidgets('the organization details are edited and kept', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('open_org_info')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('org_info_name')), 'আলোর পাঠশালা উচ্চ বিদ্যালয়');
    await tester.enterText(find.byKey(const Key('org_info_address')), 'মিরপুর ১০, ঢাকা');
    await tester.tap(find.byKey(const Key('org_info_save')));
    await tester.pumpAndSettle();
    final saved = await services.repository.getProfile();
    expect(saved!.name, 'আলোর পাঠশালা উচ্চ বিদ্যালয়');
    expect(saved.address, 'মিরপুর ১০, ঢাকা');
    expect(saved.businessType, BusinessType.school);
    expect(services.dataReloads.value, 1);
  });

  testWidgets('a label is renamed in Bangla letters only', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('open_rename_terms')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rename_people_student')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('rename_field')), 'Students');
    await tester.tap(find.byKey(const Key('rename_save')));
    await tester.pumpAndSettle();
    expect(find.text(t('rename_bangla_only')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('rename_field')), 'ছাত্র-ছাত্রী');
    await tester.tap(find.byKey(const Key('rename_save')));
    await tester.pumpAndSettle();
    expect(AppText.get(locale, 'people_student'), 'ছাত্র-ছাত্রী');
    expect(find.text('ছাত্র-ছাত্রী'), findsOneWidget);
  });

  testWidgets('the app lock turns on, locks now and opens with the phone lock', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('app_lock_switch')));
    await tester.pumpAndSettle();
    expect(services.appLock.enabled.value, isTrue);
    expect(find.text(t('app_lock_on')), findsOneWidget);
    await tester.tap(find.byKey(const Key('app_lock_now')));
    await tester.pump();
    expect(services.appLock.locked.value, isTrue);

    auth.pass = false;
    await tester.pumpWidget(MaterialApp(home: LockScreen(lock: services.appLock, locale: locale, title: 'আলোর পাঠশালা')));
    await tester.pumpAndSettle();
    expect(find.text(t('app_unlock_failed')), findsOneWidget);
    auth.pass = true;
    await tester.tap(find.byKey(const Key('app_unlock')));
    await tester.pumpAndSettle();
    expect(services.appLock.locked.value, isFalse);
  });
}
