import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/staff.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/staff/staff_screens.dart';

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

AppServices _services(InMemoryStore store) {
  final repository = DefaultBusinessRepository(store);
  return AppServices(
    store: store,
    repository: repository,
    onboarding: OnboardingService(repository),
    diagnostics: DiagnosticCollector(),
    exportService: DefaultExportService(store: store, reportSource: _FixedReportSource()),
    diagnosticsReportSource: _FixedReportSource(),
    shareService: _NoopShareService(),
    exportFileAdapter: () async => _FakeExportAdapter(),
    appVersionLabel: '0.1.0 (1)',
  );
}

void main() {
  for (final locale in AppLocale.values) {
    String t(String key) => AppText.get(locale, key);

    testWidgets('add a staff member and pay their salary in ${locale.name}', (tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final store = InMemoryStore();
      final services = _services(store);
      await tester.pumpWidget(MaterialApp(home: StaffListScreen(services: services, locale: locale)));
      await tester.pumpAndSettle();
      expect(find.text(t('staff_empty')), findsOneWidget);

      await tester.tap(find.text(t('staff_add')).last);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, t('staff_name')), 'Karim');
      await tester.enterText(find.widgetWithText(TextField, t('staff_monthly_salary')), '12000');
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('save')));
      await tester.pumpAndSettle();
      expect(find.text('Karim'), findsOneWidget);

      await tester.tap(find.text('Karim'));
      await tester.pumpAndSettle();
      expect(find.text(locale == AppLocale.bangla ? '৳১২০০০' : 'BDT 12000'), findsWidgets);

      await tester.tap(find.text(t('staff_pay_salary')));
      await tester.pumpAndSettle();
      final amount = tester.widget<TextField>(find.byKey(const Key('staff_payment_amount')));
      expect(amount.controller!.text, '12000');
      await tester.enterText(find.byKey(const Key('staff_payment_amount')), '10000');
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('save')));
      await tester.pumpAndSettle();

      final expense = (await store.loadTransactions()).single;
      expect(expense.type, TransactionType.expense);
      expect(expense.category, 'salary');
      expect(expense.totalMinor, 1000000);
      expect(find.text(locale == AppLocale.bangla ? '৳২০০০' : 'BDT 2000'), findsOneWidget);
    });
  }

  testWidgets('attendance marks one status per person for the day', (tester) async {
    final store = InMemoryStore();
    final services = _services(store);
    await services.staff.saveStaff(StaffMember(id: 's1', name: 'Asha', joinedOn: DateTime(2026, 1, 1)));
    final now = DateTime(2026, 11, 20, 10);
    await tester.pumpWidget(MaterialApp(
      home: StaffAttendanceScreen(services: services, locale: AppLocale.english, now: now),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('s1-present')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('s1-leave')));
    await tester.pumpAndSettle();
    final marks = await services.staff.getAttendance(from: DateTime(2026, 11, 20), to: DateTime(2026, 11, 21));
    expect(marks.single.status, StaffAttendanceStatus.leave);
    expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('s1-leave'))).selected, isTrue);
  });
}
