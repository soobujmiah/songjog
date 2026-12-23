import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/member_pass.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/common/ui_kit.dart';
import 'package:songjog/presentation/member/member_home_screen.dart';
import 'package:songjog/presentation/welcome/welcome_page.dart';
import 'package:songjog/domain/models/business_profile.dart';

class _Report implements DiagnosticReportSource {
  @override
  DiagnosticReport build() => DiagnosticReport(
        appVersion: '0.1.0',
        buildNumber: '1',
        platform: 'android',
        deviceModel: 'test',
        osVersion: '16',
        locale: 'bn',
        runtimeMode: 'test',
        events: const [],
      );
}

class _Exports implements ExportFileAdapter {
  @override
  Future<String> save(ExportPayload payload) async => 'memory:/${payload.filename}';

  @override
  Future<void> share(ExportPayload payload) async {}
}

class _Share implements ShareService {
  @override
  Future<bool> shareFile({required String path, required String mimeType, String? title}) async => true;
}

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);
  late AppServices services;

  setUp(() {
    final store = InMemoryStore();
    final repository = DefaultBusinessRepository(store);
    services = AppServices(
      store: store,
      repository: repository,
      onboarding: OnboardingService(repository),
      diagnostics: DiagnosticCollector(),
      exportService: DefaultExportService(store: store, reportSource: _Report()),
      diagnosticsReportSource: _Report(),
      shareService: _Share(),
      exportFileAdapter: () async => _Exports(),
      appVersionLabel: '0.1.0 (1)',
    );
  });
  tearDown(MemberPassFiles.resetForTests);

  testWidgets('a pass file from a school shows dues, receipts and results', (tester) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final pass = MemberPass(
      orgId: 'org1',
      orgName: 'আলোর পাঠশালা',
      orgType: 'school',
      personId: 'rima',
      personName: 'রিমা',
      issuedAt: DateTime(2026, 12, 20),
      charges: [PassMoney(purpose: 'ভর্তি ফি', amountMinor: 200000, at: DateTime(2026, 1, 2))],
      payments: [PassMoney(purpose: 'ভর্তি ফি', amountMinor: 50000, at: DateTime(2026, 1, 3), method: 'cash', receiptNo: 'c1')],
      results: [PassResult(exam: 'অর্ধবার্ষিক', heldOn: DateTime(2026, 6, 1), subjects: const [('গণিত', 78, 100, 'A')])],
    );
    MemberPassFiles.pick = () async => pass.encode();
    await tester.pumpWidget(MaterialApp(
      home: MemberHomeScreen(services: services, locale: locale, clock: () => DateTime(2026, 12, 23)),
    ));
    await tester.pumpAndSettle();
    expect(find.text(t('member_no_orgs')), findsOneWidget);

    await tester.tap(find.byKey(const Key('member_pass_add')));
    await tester.pumpAndSettle();
    expect(find.text('আলোর পাঠশালা'), findsOneWidget);
    expect(find.text(formatMoney(150000, locale)), findsOneWidget);

    await tester.tap(find.byKey(const Key('member_pass_rima')));
    await tester.pumpAndSettle();
    expect(find.text(formatMoney(150000, locale)), findsOneWidget);
    await tester.tap(find.text(t('member_tab_results')));
    await tester.pumpAndSettle();
    expect(find.text('অর্ধবার্ষিক'), findsOneWidget);
  });

  testWidgets('a wrong file is turned away', (tester) async {
    MemberPassFiles.pick = () async => '{"hello": 1}';
    await tester.pumpWidget(MaterialApp(home: MemberHomeScreen(services: services, locale: locale)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('member_pass_add')));
    await tester.pumpAndSettle();
    expect(find.text(t('member_pass_bad_file')), findsOneWidget);
  });

  testWidgets('choosing to receive services opens the member home, with no business details', (tester) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: WelcomePage(services: services, locale: locale)));
    await tester.pumpAndSettle();
    expect(find.text(t('welcome_who')), findsOneWidget);
    await tester.tap(find.byKey(const Key('welcome_member')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('welcome_name')), 'রিমা');
    await tester.tap(find.byKey(const Key('welcome_name_go')));
    await tester.pumpAndSettle();
    expect((await services.repository.getProfile())!.businessType, BusinessType.member);
    expect(find.text(t('member_home_title')), findsOneWidget);
  });
}
