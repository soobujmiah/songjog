import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/institution/institution_repository.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/models/clinical_records.dart';
import 'package:songjog/domain/models/institution_records.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/clinic/medicine_store_screen.dart';
import 'package:songjog/presentation/clinic/prescription_screens.dart';
import 'package:songjog/presentation/clinic/ward_screens.dart';
import 'package:songjog/domain/workspace/workspace_profile.dart';

class _MemoryExportAdapter implements ExportFileAdapter {
  @override
  Future<String> save(ExportPayload payload) async => 'memory:/${payload.filename}';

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

  const napa = Medicine(id: 'napa', name: 'নাপা', strength: '৫০০', form: MedicineForm.tablet, unitPriceMinor: 120, reorderLevel: 10);

  late AppServices services;
  late InMemoryInstitutionRepository institution;

  setUp(() async {
    final store = InMemoryStore();
    final repository = DefaultBusinessRepository(store);
    institution = InMemoryInstitutionRepository();
    services = AppServices(
      store: store,
      repository: repository,
      onboarding: OnboardingService(repository),
      diagnostics: DiagnosticCollector(),
      exportService: DefaultExportService(store: store, reportSource: _FixedReportSource()),
      diagnosticsReportSource: _FixedReportSource(),
      shareService: _NoopShareService(),
      exportFileAdapter: () async => _MemoryExportAdapter(),
      appVersionLabel: '0.1.0 (1)',
      institution: institution,
    );
    await store.saveBusinessProfile(const BusinessProfile(
      id: 'p1',
      name: 'সেবা ক্লিনিক',
      workspaceKind: WorkspaceKind.institution,
      businessType: BusinessType.healthcareInstitution,
    ));
    await institution.savePerson(Person(id: 'patient', name: 'আমিনা', createdAt: DateTime(2026, 1, 1)));
    await services.clinical.saveMedicine(napa);
  });

  testWidgets('the store warns when a medicine runs low and receiving stock clears it', (tester) async {
    await services.clinical.addStockMovement(StockMovement(
        id: 'm1', medicineId: 'napa', quantity: 4, kind: StockMovementKind.received, at: DateTime(2026, 12, 1)));
    await tester.pumpWidget(MaterialApp(home: MedicineStoreScreen(services: services, locale: locale)));
    await tester.pumpAndSettle();
    expect(find.text(t('medicines_low_count').replaceFirst('{count}', '১')), findsOneWidget);

    await tester.tap(find.text('নাপা ৫০০'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('stock_receive')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, t('stock_quantity')), '১০০');
    await tester.tap(find.text(t('save')));
    await tester.pumpAndSettle();
    expect((await services.clinical.getStock())['napa'], 104);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(t('medicines_low_count').replaceFirst('{count}', '১')), findsNothing);
  });

  testWidgets('dispensing a prescription takes stock and bills the patient', (tester) async {
    await services.clinical.addStockMovement(StockMovement(
        id: 'm1', medicineId: 'napa', quantity: 50, kind: StockMovementKind.received, at: DateTime(2026, 12, 1)));
    await services.clinical.savePrescription(Prescription(
      id: 'rx1',
      personId: 'patient',
      issuedAt: DateTime(2026, 12, 2),
      items: const [PrescriptionItem(medicineName: 'নাপা ৫০০', medicineId: 'napa', dose: '1+0+1', days: 5)],
    ));
    await tester.pumpWidget(
      MaterialApp(home: PrescriptionViewScreen(services: services, locale: locale, prescriptionId: 'rx1')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(t('rx_dispense')));
    await tester.pumpAndSettle();
    expect(find.text(t('rx_dispense_title')), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, t('rx_dispense')).last);
    await tester.pumpAndSettle();

    expect((await services.clinical.getStock())['napa'], 40);
    final ledger = await institution.getLedger('patient');
    expect(ledger.charges.single.amountMinor, 1200);
    expect(ledger.charges.single.purpose, t('rx_bill_purpose'));
    expect(find.text(t('rx_dispensed')), findsOneWidget);
  });

  testWidgets('a bed is added, a patient admitted, and discharge charges the rent', (tester) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    var now = DateTime(2026, 12, 20, 10);
    await tester.pumpWidget(MaterialApp(
      home: BedBoardScreen(services: services, workspace: WorkspaceProfileRegistry.healthcare, locale: locale, clock: () => now),
    ));
    await tester.pumpAndSettle();
    expect(find.text(t('ward_empty')), findsOneWidget);

    await tester.tap(find.byKey(const Key('ward_add_bed')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ward_bed_label')), 'শয্যা ১');
    await tester.enterText(find.byKey(const Key('ward_bed_ward')), 'মহিলা ওয়ার্ড');
    await tester.enterText(find.byKey(const Key('ward_bed_rent')), '৫০০');
    await tester.tap(find.byKey(const Key('ward_bed_save')));
    await tester.pumpAndSettle();
    final bed = (await services.ward()).beds.single;
    expect(bed.dailyMinor, 50000);

    await tester.tap(find.byKey(Key('bed_${bed.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('patient_patient')));
    await tester.pumpAndSettle();
    expect((await services.ward()).occupied, 1);

    now = DateTime(2026, 12, 22, 18);
    await tester.tap(find.byKey(Key('bed_${bed.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ward_discharge')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ward_summary_diagnosis')), 'টাইফয়েড জ্বর');
    await tester.tap(find.byKey(const Key('ward_discharge_yes')));
    await tester.pumpAndSettle();
    expect((await services.ward()).occupied, 0);
    expect(find.text('টাইফয়েড জ্বর'), findsOneWidget);
    final ledger = await institution.getLedger('patient');
    expect(ledger.charges.single.amountMinor, 3 * 50000);
  });

  testWidgets('an ambulance trip adds its fee to the patient', (tester) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: AmbulanceScreen(services: services, workspace: WorkspaceProfileRegistry.healthcare, locale: locale)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ambulance_add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('patient_patient')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ambulance_from')), 'মিরপুর');
    await tester.enterText(find.byKey(const Key('ambulance_to')), 'হাসপাতাল');
    await tester.enterText(find.byKey(const Key('ambulance_fee')), '১২০০');
    await tester.tap(find.byKey(const Key('ambulance_save')));
    await tester.pumpAndSettle();
    expect((await services.ward()).trips.single.feeMinor, 120000);
    expect((await institution.getLedger('patient')).balanceMinor, 120000);
    expect(find.text('মিরপুর থেকে হাসপাতাল'), findsOneWidget);
  });
}
