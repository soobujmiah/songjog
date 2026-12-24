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
import 'package:songjog/data/remote/organization_api.dart';
import 'package:songjog/data/remote/organization_page_api.dart';
import 'package:songjog/presentation/lms/lesson_media.dart';
import 'package:songjog/presentation/organization/organization_page_screens.dart';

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


Map<String, Object?> _page({bool published = false, String? tagline, String? phone}) => {
      'organizationId': 'org-1',
      'name': 'আলোর পাঠশালা',
      'orgType': 'school',
      'tagline': tagline,
      'about': null,
      'address': 'মিরপুর, ঢাকা',
      'phone': phone,
      'whatsapp': null,
      'email': null,
      'openingHours': null,
      'facebookUrl': null,
      'mapUrl': null,
      'logoUrl': null,
      'coverUrl': null,
      'themeColor': null,
      'published': published,
      'canEdit': true,
    };

class _Transport implements ApiTransport {
  final calls = <String>[];
  final bodies = <String, Object?>{};
  final tokens = <String, String?>{};

  @override
  Future<ApiResponse> send(String method, String path, {Object? body, String? token}) async {
    final key = '$method $path';
    calls.add(key);
    bodies[key] = body;
    tokens[key] = token;
    switch (key) {
      case 'GET /orgs/org-1/page/edit':
        return ApiResponse(200, _page());
      case 'PUT /orgs/org-1/page':
        final sent = Map<String, Object?>.from(body! as Map);
        return ApiResponse(200, {..._page(), ...sent});
      case 'GET /orgs/org-1/page':
        return ApiResponse(200, {
          ..._page(published: true, tagline: 'সবার জন্য মানসম্মত শিক্ষা', phone: '01712345678'),
          'canEdit': false,
        });
      case 'GET /orgs/org-2/page':
        return const ApiResponse(404, {'message': 'error.org_page.not_found'});
      case 'GET /orgs/pages/search?q=%E0%A6%86%E0%A6%B2%E0%A7%8B':
        return const ApiResponse(200, [
          {'organizationId': 'org-1', 'name': 'আলোর পাঠশালা', 'orgType': 'school', 'address': 'মিরপুর, ঢাকা'},
        ]);
    }
    return const ApiResponse(404, {'message': 'error.not_found'});
  }
}

const _membership = MembershipContext(
  membershipId: 'm-own',
  role: 'owner',
  status: 'active',
  organization: OrganizationInfo(id: 'org-1', name: 'আলোর পাঠশালা', orgType: 'school'),
);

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

  void tallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 4200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  tearDown(LessonMedia.resetForTests);

  group('helpers', () {
    test('WhatsApp links add 880 to a local number and accept Bangla digits', () {
      expect(whatsappUri('০১৭১২-৩৪৫৬৭৮').toString(), 'https://wa.me/8801712345678');
      expect(whatsappUri('+880 1712 345678').toString(), 'https://wa.me/8801712345678');
    });

    test('call links keep only digits and a leading plus', () {
      expect(phoneUri('+880 1712 345678').toString(), 'tel:+8801712345678');
    });

    test('page colours and type labels', () {
      expect(pageColor('#0B7A75'), const Color(0xFF0B7A75));
      expect(pageColor('teal'), isNull);
      expect(orgTypeLabel('generalShop', locale), t('business_type_general_shop'));
      expect(orgTypeLabel('notAType', locale), '');
    });

    test('an empty field is sent as an empty string so the server clears it', () {
      final page = OrganizationPage.fromJson(_page());
      final json = page.toUpdateJson();
      expect(json['tagline'], '');
      expect(json['address'], 'মিরপুর, ঢাকা');
      expect(json['published'], false);
    });
  });

  test('search needs two letters and sends the query encoded, without a token', () async {
    final (app, transport) = await services();
    final api = OrganizationPageApi(app.auth);
    expect(await api.search('আ'), isEmpty);
    expect(transport.calls, isEmpty);

    final results = await api.search(' আলো ');
    expect(results.single.name, 'আলোর পাঠশালা');
    expect(transport.tokens.values.single, isNull);
  });

  testWidgets('an owner fills in the page, previews it and publishes it', (tester) async {
    tallView(tester);
    final (app, transport) = await services();
    await tester.pumpWidget(MaterialApp(
      home: OrganizationPageEditorScreen(services: app, membership: _membership, locale: locale),
    ));
    await tester.pumpAndSettle();
    expect(transport.calls, contains('GET /orgs/org-1/page/edit'));
    expect(find.text('মিরপুর, ঢাকা'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('page_field_tagline')), 'সবার জন্য মানসম্মত শিক্ষা');
    await tester.enterText(find.byKey(const Key('page_field_phone')), '০১৭১২৩৪৫৬৭৮');
    await tester.enterText(find.byKey(const Key('page_field_logoUrl')), 'http://example.com/logo.png');
    await tester.tap(find.byKey(const Key('page_save')));
    await tester.pumpAndSettle();
    expect(find.text(t('page_invalid_link')), findsOneWidget);
    expect(transport.calls, isNot(contains('PUT /orgs/org-1/page')));

    await tester.enterText(find.byKey(const Key('page_field_logoUrl')), '');
    await tester.tap(find.byKey(const Key('page_color_#1565C0')));
    await tester.tap(find.byKey(const Key('page_published_switch')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('page_preview_button')));
    await tester.pumpAndSettle();
    expect(find.text('সবার জন্য মানসম্মত শিক্ষা'), findsOneWidget);
    expect(find.byKey(const Key('page_action_call')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('page_save')));
    await tester.pumpAndSettle();
    final sent = transport.bodies['PUT /orgs/org-1/page']! as Map;
    expect(sent['tagline'], 'সবার জন্য মানসম্মত শিক্ষা');
    expect(sent['phone'], '01712345678');
    expect(sent['logoUrl'], '');
    expect(sent['themeColor'], '#1565C0');
    expect(sent['published'], true);
    expect(transport.tokens['PUT /orgs/org-1/page'], 'tok');
    expect(find.text(t('page_saved_published')), findsOneWidget);
  });

  testWidgets('a visitor finds a page by name and calls from it', (tester) async {
    tallView(tester);
    final opened = <Uri>[];
    LessonMedia.openLink = (uri) async {
      opened.add(uri);
      return true;
    };
    final (app, _) = await services();
    await tester.pumpWidget(MaterialApp(home: PageSearchScreen(services: app, locale: locale)));
    expect(find.text(t('page_search_prompt')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('page_search_field')), 'আলো');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('আলোর পাঠশালা'), findsOneWidget);

    await tester.tap(find.text('আলোর পাঠশালা'));
    await tester.pumpAndSettle();
    expect(find.byType(OrganizationPageView), findsOneWidget);
    expect(find.text('সবার জন্য মানসম্মত শিক্ষা'), findsOneWidget);
    expect(find.text(t('business_type_school')), findsOneWidget);

    await tester.tap(find.byKey(const Key('page_action_call')));
    await tester.pumpAndSettle();
    expect(opened.single.toString(), 'tel:01712345678');
  });

  testWidgets('an unpublished page tells the visitor it is not published', (tester) async {
    final (app, _) = await services();
    await tester.pumpWidget(MaterialApp(
      home: PublicPageScreen(api: OrganizationPageApi(app.auth), orgId: 'org-2', locale: locale),
    ));
    await tester.pumpAndSettle();
    expect(find.text(t('page_not_found')), findsOneWidget);
  });
}
