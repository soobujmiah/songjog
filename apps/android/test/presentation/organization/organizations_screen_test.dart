import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/auth/auth_service.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/remote/api_client.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/organization/organization_members_screen.dart';
import 'package:songjog/presentation/organization/organizations_screen.dart';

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

class _Transport implements ApiTransport {
  final calls = <String>[];
  bool approved = false;

  @override
  Future<ApiResponse> send(String method, String path, {Object? body, String? token}) async {
    calls.add('$method $path');
    switch ('$method $path') {
      case 'GET /orgs/mine':
        return const ApiResponse(200, [
          {
            'membershipId': 'm-own',
            'role': 'owner',
            'status': 'active',
            'organization': {'id': 'org-1', 'name': 'আলোর পাঠশালা', 'orgType': 'school', 'joinCode': 'ABCD2345'},
          },
          {
            'membershipId': 'm-cust',
            'role': 'customer',
            'status': 'pending',
            'organization': {'id': 'org-2', 'name': 'রিমা স্টোর', 'orgType': 'generalShop', 'joinCode': null},
          },
        ]);
      case 'GET /orgs/org-1/members':
        return ApiResponse(200, _members());
      case 'POST /orgs/org-1/members/m-2/approve':
        approved = true;
        return ApiResponse(200, _members());
    }
    return const ApiResponse(404, {'message': 'error.not_found'});
  }

  List<Map<String, Object?>> _members() => [
        {'membershipId': 'm-own', 'role': 'owner', 'status': 'active', 'displayName': 'মালিক'},
        {'membershipId': 'm-2', 'role': 'student', 'status': approved ? 'active' : 'pending', 'displayName': 'রিমা'},
      ];
}

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);

  Future<(AppServices, _Transport)> services() async {
    final store = InMemoryStore();
    final repository = DefaultBusinessRepository(store);
    final transport = _Transport();
    final storage = MemorySessionStorage();
    await storage.write(const StoredSession(token: 'tok', userId: 'u1', email: 'owner@example.test'));
    final auth = AuthService(api: ApiClient(transport), storage: storage);
    await auth.restore();
    return (
      AppServices(
        store: store,
        repository: repository,
        onboarding: OnboardingService(repository),
        diagnostics: DiagnosticCollector(),
        exportService: DefaultExportService(store: store, reportSource: _FixedReportSource()),
        diagnosticsReportSource: _FixedReportSource(),
        shareService: _NoopShareService(),
        exportFileAdapter: () async => _FakeExportAdapter(),
        appVersionLabel: '0.1.0 (1)',
        auth: auth,
      ),
      transport,
    );
  }

  testWidgets('one account shows each organization with its own role', (tester) async {
    final (app, _) = await services();
    await tester.pumpWidget(MaterialApp(home: OrganizationsScreen(services: app, locale: locale)));
    await tester.pumpAndSettle();

    expect(find.text('আলোর পাঠশালা'), findsOneWidget);
    expect(find.text('${t('member_role_owner')} · ${t('membership_status_active')}'), findsOneWidget);
    expect(find.text('রিমা স্টোর'), findsOneWidget);
    expect(find.text('${t('member_role_customer')} · ${t('membership_status_pending')}'), findsOneWidget);
    expect(find.text(t('org_join_with_code')), findsOneWidget);
  });

  testWidgets('an owner sees the join code and approves a pending request', (tester) async {
    final (app, transport) = await services();
    await tester.pumpWidget(MaterialApp(home: OrganizationsScreen(services: app, locale: locale)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('আলোর পাঠশালা'));
    await tester.pumpAndSettle();
    expect(find.byType(OrganizationMembersScreen), findsOneWidget);
    expect(find.text('ABCD2345'), findsOneWidget);
    expect(find.text('রিমা'), findsOneWidget);

    await tester.tap(find.byTooltip(t('org_approve')));
    await tester.pumpAndSettle();
    expect(transport.approved, isTrue);
    expect(transport.calls, contains('POST /orgs/org-1/members/m-2/approve'));
    expect(find.text(t('org_no_requests')), findsOneWidget);
  });

  testWidgets('signed out, the screen asks to sign in and sends nothing', (tester) async {
    final (app, transport) = await services();
    await app.auth.signOut();
    transport.calls.clear();
    await tester.pumpWidget(MaterialApp(home: OrganizationsScreen(services: app, locale: locale)));
    await tester.pumpAndSettle();

    expect(find.text(t('org_sign_in_first')), findsOneWidget);
    expect(transport.calls, isEmpty);
  });
}
