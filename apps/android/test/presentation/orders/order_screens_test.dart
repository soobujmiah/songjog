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
import 'package:songjog/presentation/orders/order_screens.dart';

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



Map<String, Object?> _order(String id, String status, List<String> next) => {
      'orderId': id,
      'status': status,
      'paymentMethod': 'cod',
      'totalBdt': '620.00',
      'advanceAmountBdt': '0.00',
      'deliveryDeadlineAt': null,
      'createdAt': '2026-12-20T04:00:00.000Z',
      'merchantRoleId': 'role-m',
      'items': [
        {'listingId': 'l1', 'titleBn': 'এলইডি বাল্ব', 'titleEn': 'LED bulb', 'quantity': 2, 'unitPriceBdt': '310.00'},
      ],
      'nextStatuses': next,
    };

class _Transport implements ApiTransport {
  _Transport({this.admin = true});

  final bool admin;
  final calls = <String>[];
  final bodies = <String, Object?>{};
  final tokens = <String, String?>{};
  String customerStatus = 'created';
  String merchantStatus = 'created';
  bool decided = false;

  @override
  Future<ApiResponse> send(String method, String path, {Object? body, String? token}) async {
    final key = '$method $path';
    calls.add(key);
    bodies[key] = body;
    tokens[key] = token;
    switch (key) {
      case 'GET /orders/mine':
        return ApiResponse(200, [
          _order('o1', customerStatus, customerStatus == 'created' ? ['cancelled'] : []),
          _order('o0', 'delivered', []),
        ]);
      case 'POST /orders/o1/status':
        customerStatus = (body! as Map)['to'] as String;
        return ApiResponse(200, _order('o1', customerStatus, []));
      case 'GET /auth/roles':
        return const ApiResponse(200, [
          {'id': 'role-c', 'type': 'customer', 'kycVerified': false},
          {'id': 'role-m', 'type': 'merchant', 'kycVerified': true},
        ]);
      case 'POST /auth/roles/switch':
        return const ApiResponse(200, {'status': 'switched', 'token': 'tok-m', 'roleType': 'merchant'});
      case 'GET /orders/merchant':
        return ApiResponse(200, [
          _order('o2', merchantStatus, merchantStatus == 'created' ? ['confirmed', 'cancelled'] : ['preparing']),
        ]);
      case 'POST /orders/o2/status':
        merchantStatus = (body! as Map)['to'] as String;
        return ApiResponse(200, _order('o2', merchantStatus, ['preparing']));
      case 'GET /admin/kyc/pending':
        if (!admin) return const ApiResponse(404, {'message': 'Cannot GET'});
        return ApiResponse(200, [
          if (!decided)
            {
              'roleId': 'role-x',
              'userId': 'u9',
              'roleType': 'merchant',
              'businessNameBn': 'করিম ইলেকট্রনিক্স',
              'phoneE164': '+8801712345678',
              'nidNumber': '1234567890',
              'submissionId': 's1',
              'documentUrls': ['https://drive.google.com/file/d/abc/view'],
              'submittedAt': '2026-12-22T10:00:00.000Z',
            },
        ]);
      case 'POST /admin/kyc/role-x/decision':
        decided = true;
        return const ApiResponse(201, {'roleId': 'role-x', 'status': 'rejected'});
    }
    return const ApiResponse(404, {'message': 'error.not_found'});
  }
}

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);

  Future<(AppServices, _Transport)> services({bool admin = true}) async {
    final store = InMemoryStore();
    final repository = DefaultBusinessRepository(store);
    final transport = _Transport(admin: admin);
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
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  test('server taka text becomes poisha', () {
    expect(takaTextToMinor('620.00'), 62000);
    expect(takaTextToMinor('0.5'), 50);
    expect(takaTextToMinor('x'), 0);
    expect(isOpenOrder('preparing'), isTrue);
    expect(isOpenOrder('delivered'), isFalse);
  });

  test('switching role stores the new token and the active role', () async {
    final (app, transport) = await services();
    expect(await app.auth.switchRole('role-m'), isTrue);
    expect(app.auth.session.value?.token, 'tok-m');
    expect(app.auth.session.value?.activeRoleId, 'role-m');
    expect(transport.bodies['POST /auth/roles/switch'], {'roleId': 'role-m'});
  });

  testWidgets('a customer sees open and finished orders and cancels one after confirming', (tester) async {
    tallView(tester);
    final (app, transport) = await services();
    await tester.pumpWidget(MaterialApp(home: MyOrdersScreen(services: app, locale: locale)));
    await tester.pumpAndSettle();

    expect(find.text('${t('orders_open')} (১)'), findsOneWidget);
    expect(find.text('${t('orders_done')} (১)'), findsOneWidget);
    expect(find.text('এলইডি বাল্ব × ২'), findsNWidgets(2));
    expect(find.text('৳৬২০'), findsWidgets);
    expect(find.text(t('order_payment_cod')), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('move_o1_cancelled')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('order_keep')));
    await tester.pumpAndSettle();
    expect(transport.calls, isNot(contains('POST /orders/o1/status')));

    await tester.tap(find.byKey(const Key('move_o1_cancelled')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_cancel_order')));
    await tester.pumpAndSettle();
    expect(transport.bodies['POST /orders/o1/status'], {'to': 'cancelled'});
    expect(find.text('${t('orders_done')} (২)'), findsOneWidget);
  });

  testWidgets('a seller acts as their seller role and accepts an order', (tester) async {
    tallView(tester);
    final (app, transport) = await services();
    await tester.pumpWidget(MaterialApp(home: SellerOrdersScreen(services: app, locale: locale)));
    await tester.pumpAndSettle();

    expect(transport.calls, containsAllInOrder(['GET /auth/roles', 'POST /auth/roles/switch', 'GET /orders/merchant']));
    expect(transport.tokens['GET /orders/merchant'], 'tok-m');
    expect(find.text(t('order_status_created')), findsOneWidget);

    await tester.tap(find.byKey(const Key('move_o2_confirmed')));
    await tester.pumpAndSettle();
    expect(transport.bodies['POST /orders/o2/status'], {'to': 'confirmed'});
    expect(find.text(t('order_status_confirmed')), findsOneWidget);
    expect(find.byKey(const Key('move_o2_preparing')), findsOneWidget);
  });

  testWidgets('an admin rejects a seller with a reason', (tester) async {
    tallView(tester);
    final (app, transport) = await services();
    await tester.pumpWidget(MaterialApp(home: KycReviewScreen(services: app, locale: locale)));
    await tester.pumpAndSettle();
    expect(find.text('করিম ইলেকট্রনিক্স'), findsOneWidget);
    expect(find.text('${t('kyc_nid')}: 1234567890'), findsOneWidget);

    await tester.tap(find.byKey(const Key('kyc_reject_role-x')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reason_kyc.reject.details_mismatch')));
    await tester.pumpAndSettle();
    expect(transport.bodies['POST /admin/kyc/role-x/decision'], {
      'decision': 'rejected',
      'reasonKey': 'kyc.reject.details_mismatch',
    });
    expect(find.text(t('kyc_queue_empty')), findsOneWidget);
  });

  testWidgets('someone who is not an admin sees that the queue is for admins', (tester) async {
    final (app, _) = await services(admin: false);
    await tester.pumpWidget(MaterialApp(home: KycReviewScreen(services: app, locale: locale)));
    await tester.pumpAndSettle();
    expect(find.text(t('kyc_admins_only')), findsOneWidget);
  });
}
