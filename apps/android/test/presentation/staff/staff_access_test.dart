import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/application/security/staff_session.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/models/staff.dart';
import 'package:songjog/domain/models/staff_access.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/domain/workspace/workspace_profile.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/staff/staff_access_screen.dart';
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

StaffAccess _cashier(String pin) {
  final salt = newSalt(Random(1));
  return StaffAccess(
    staffId: 's1',
    name: 'রাকিব',
    role: StaffRole.cashier,
    modules: {WorkspaceModule.sales, WorkspaceModule.customers},
    salt: salt,
    pinHash: hashPin(salt, pin),
  );
}

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);

  test('PINs are kept only as salted hashes, and the book survives storage', () {
    final access = _cashier('2468');
    expect(access.pinHash, isNot(contains('2468')));
    expect(access.checks('2468'), isTrue);
    expect(access.checks('1357'), isFalse);
    expect(validPin('123'), isFalse);
    expect(validPin('12a4'), isFalse);
    expect(validPin('123456'), isTrue);

    final book = const StaffAccessBook().withOwnerPin('9999', random: Random(2)).put(access);
    final back = StaffAccessBook.decode(book.encode());
    expect(back.ownerChecks('9999'), isTrue);
    expect(back.ownerChecks('0000'), isFalse);
    expect(back.of('s1')!.modules, {WorkspaceModule.sales, WorkspaceModule.customers});
    expect(back.encode(), isNot(contains('9999')));
    expect(StaffAccessBook.decode('{"people":[{"staff_id":1}]}').people, isEmpty);
    expect(StaffAccessBook.decode('nonsense').hasOwnerPin, isFalse);
  });

  test('a staff session limits modules, never edits, and stays across a restart', () async {
    final values = <String, String>{};
    var now = DateTime(2026, 12, 23, 10);
    StaffSession make() => StaffSession(read: (k) async => values[k], write: (k, v) async => values[k] = v, clock: () => now);
    final session = make();
    await session.saveBook(const StaffAccessBook().withOwnerPin('9999').put(_cashier('2468')));
    expect(session.isOwner, isTrue);
    expect(session.canEdit, isTrue);

    expect(await session.signIn('s1', '1111'), isFalse);
    expect(await session.signIn('s1', '2468'), isTrue);
    expect(session.canEdit, isFalse);
    expect(session.canOpenSettings, isFalse);
    expect(session.canSeeReports, isFalse);
    expect(session.allows(WorkspaceModule.sales), isTrue);
    expect(session.allows(WorkspaceModule.expenses), isFalse);
    expect(session.allows(WorkspaceModule.staff), isFalse);
    final limited = session.limit(WorkspaceProfileRegistry.commerce);
    expect(limited.modules, [WorkspaceModule.sales, WorkspaceModule.customers]);

    final restarted = make();
    await restarted.load();
    expect(restarted.current.value?.staffId, 's1');

    for (var i = 0; i < StaffSession.maxTries; i++) {
      expect(await restarted.backToOwner('0000'), isFalse);
    }
    expect(restarted.waitSeconds, greaterThan(0));
    expect(await restarted.backToOwner('9999'), isFalse, reason: 'still waiting');
    now = now.add(const Duration(seconds: 31));
    expect(await restarted.backToOwner('9999'), isTrue);
    expect(restarted.isOwner, isTrue);

    // Pausing a signed-in staff member hands the phone back to the owner view.
    expect(await restarted.signIn('s1', '2468'), isTrue);
    await restarted.saveBook(restarted.book.put(restarted.book.of('s1')!.copyWith(active: false)));
    expect(restarted.isOwner, isTrue);
    expect(await restarted.signIn('s1', '2468'), isFalse);
  });

  testWidgets('the owner gives a cashier access, the cashier sees only selling, and only the owner PIN brings settings back',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final services = _services();
    await services.repository.saveProfile(const BusinessProfile(
      id: 'p1',
      name: 'রহিম স্টোর',
      workspaceKind: WorkspaceKind.business,
      businessType: BusinessType.generalShop,
    ));
    await services.staff.saveStaff(StaffMember(id: 's1', name: 'রাকিব', joinedOn: DateTime(2026, 1, 1)));

    await tester.pumpWidget(MaterialApp(
      home: StaffAccessScreen(services: services, workspace: WorkspaceProfileRegistry.commerce, locale: locale),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('staff_owner_pin')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pin_field')), '9999');
    await tester.enterText(find.byKey(const Key('pin_again')), '9999');
    await tester.tap(find.byKey(const Key('pin_done')));
    await tester.pumpAndSettle();
    expect(services.session.book.hasOwnerPin, isTrue);

    await tester.tap(find.byKey(const Key('staff_access_s1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('staff_access_save')));
    await tester.pumpAndSettle();
    expect(find.text(t('staff_pin_needed')), findsWidgets, reason: 'no PIN yet');
    await tester.tap(find.byKey(const Key('staff_access_pin')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pin_field')), '2468');
    await tester.enterText(find.byKey(const Key('pin_again')), '2468');
    await tester.tap(find.byKey(const Key('pin_done')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('staff_access_save')));
    await tester.pumpAndSettle();
    final access = services.session.book.of('s1')!;
    expect(access.role, StaffRole.cashier);
    expect(access.modules, containsAll([WorkspaceModule.sales, WorkspaceModule.customers, WorkspaceModule.products]));
    expect(access.modules, isNot(contains(WorkspaceModule.expenses)));

    await tester.pumpWidget(MaterialApp(home: WorkspaceShell(services: services, locale: locale)));
    await tester.pumpAndSettle();
    expect(find.byTooltip(t('settings')), findsOneWidget);
    await tester.tap(find.byKey(const Key('switch_user')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('switch_to_s1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pin_field')), '2468');
    await tester.tap(find.byKey(const Key('pin_done')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('staff_badge')), findsOneWidget);
    expect(find.byTooltip(t('settings')), findsNothing);
    expect(find.text(t('accounts_report')), findsNothing);
    expect(find.text(t('new_expense')), findsNothing);
    expect(find.text(t('dashboard_sales_today')), findsNothing);
    expect(find.text(t('pos')), findsOneWidget);

    await tester.tap(find.byKey(const Key('switch_user')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('switch_to_owner')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pin_field')), '2468');
    await tester.tap(find.byKey(const Key('pin_done')));
    await tester.pumpAndSettle();
    expect(find.text(t('staff_pin_wrong')), findsOneWidget);
    expect(find.byKey(const Key('staff_badge')), findsOneWidget);

    await tester.tap(find.byKey(const Key('switch_user')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('switch_to_owner')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pin_field')), '9999');
    await tester.tap(find.byKey(const Key('pin_done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('staff_badge')), findsNothing);
    expect(find.byTooltip(t('settings')), findsOneWidget);
    expect(find.text(t('dashboard_sales_today')), findsOneWidget);
  });
}
