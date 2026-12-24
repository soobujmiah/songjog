// Draws the main screens with real fonts so they can be looked at as
// pictures. Skipped in the regular tests; the Screen tour workflow runs
//   flutter test test/tour/screen_tour_test.dart --update-goldens
// with TOUR_FONTS pointing at a folder holding NotoSansBengali.ttf,
// Roboto.ttf and MaterialIcons-Regular.otf.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/app/app_theme.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/institution/academic_repository.dart';
import 'package:songjog/data/institution/institution_repository.dart';
import 'package:songjog/data/inventory/inventory_repository.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/academic_records.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/models/clinical_records.dart';
import 'package:songjog/domain/models/document_style.dart';
import 'package:songjog/domain/models/institution_records.dart';
import 'package:songjog/domain/models/org_records.dart';
import 'package:songjog/domain/models/own_page.dart';
import 'package:songjog/domain/models/staff.dart';
import 'package:songjog/domain/models/product.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/domain/workspace/workspace_profile.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/main.dart';
import 'package:songjog/presentation/academic/certificate_screens.dart';
import 'package:songjog/presentation/common/document_kit.dart';
import 'package:songjog/presentation/common/document_output.dart';
import 'package:songjog/presentation/documents/academic_documents.dart';
import 'package:songjog/presentation/documents/clinical_documents.dart';
import 'package:songjog/presentation/documents/member_card.dart';
import 'package:songjog/presentation/documents/receipt_documents.dart';
import 'package:songjog/presentation/org/org_governance_screens.dart';
import 'package:songjog/presentation/org/org_money_screens.dart';
import 'package:songjog/presentation/org/org_project_screens.dart';
import 'package:songjog/presentation/own_page/own_page_view.dart';
import 'package:songjog/presentation/staff/staff_access_screen.dart';
import 'package:songjog/presentation/institution/person_detail_screen.dart';
import 'package:songjog/presentation/pos/pos_screen.dart';
import 'package:songjog/presentation/security/lock_screen.dart';
import 'package:songjog/presentation/settings/document_style_screen.dart';
import 'package:songjog/presentation/settings/settings_screen.dart';
import 'package:songjog/domain/models/class_setup.dart';
import 'package:songjog/domain/models/local_course.dart';
import 'package:songjog/domain/models/ward.dart';
import 'package:songjog/presentation/clinic/ward_screens.dart';
import 'package:songjog/presentation/institution/group_setup_screen.dart';
import 'package:songjog/presentation/lms/local_courses_screen.dart';
import 'package:songjog/presentation/workspace/workspace_picker_screen.dart';

class _Export implements ExportFileAdapter {
  @override
  Future<String> save(ExportPayload payload) async => 'memory:/x';

  @override
  Future<void> share(ExportPayload payload) async {}
}

class _Share implements ShareService {
  @override
  Future<bool> shareFile({required String path, required String mimeType, String? title}) async => true;
}

class _Report implements DiagnosticReportSource {
  @override
  DiagnosticReport build() => DiagnosticReport(
        appVersion: '0.2.5',
        buildNumber: '1',
        platform: 'android',
        deviceModel: 'tour',
        osVersion: '16',
        locale: 'bn',
        runtimeMode: 'test',
        events: const [],
      );
}

Future<void> _loadFonts() async {
  final dir = Platform.environment['TOUR_FONTS'];
  if (dir == null) return;
  Future<void> load(String family, String file) async {
    final f = File('$dir/$file');
    if (!f.existsSync()) return;
    final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    await loader.load();
  }

  await load('Roboto', 'Roboto.ttf');
  await load('Noto Sans Bengali', 'NotoSansBengali.ttf');
  await load('MaterialIcons', 'MaterialIcons-Regular.otf');
}

const _now = '2026-12-23T10:30:00';

final _skip = Platform.environment['TOUR_FONTS'] == null;

void main() {
  late InMemoryStore store;
  late InMemoryInstitutionRepository institution;
  late InMemoryAcademicRepository academic;
  late InMemoryInventoryRepository inventory;
  late AppServices services;
  final now = DateTime.parse(_now);

  setUpAll(_loadFonts);

  Future<void> setup(BusinessType type, String name, {WorkspaceKind kind = WorkspaceKind.institution}) async {
    SharedPreferences.setMockInitialValues({});
    store = InMemoryStore();
    institution = InMemoryInstitutionRepository();
    academic = InMemoryAcademicRepository();
    inventory = InMemoryInventoryRepository();
    final repository = DefaultBusinessRepository(store);
    services = AppServices(
      store: store,
      repository: repository,
      onboarding: OnboardingService(repository),
      diagnostics: DiagnosticCollector(),
      exportService: DefaultExportService(store: store, reportSource: _Report()),
      diagnosticsReportSource: _Report(),
      shareService: _Share(),
      exportFileAdapter: () async => _Export(),
      appVersionLabel: '0.2.5 (1)',
      institution: institution,
      academic: academic,
      inventory: inventory,
    );
    await store.saveBusinessProfile(BusinessProfile(
      id: 'p1',
      name: name,
      workspaceKind: kind,
      businessType: type,
      phone: '০১৭১১-০০০০০০',
      address: 'মিরপুর ১০, ঢাকা',
    ));
  }

  Future<void> shot(WidgetTester tester, String name, Widget home, {bool dark = false, bool settle = true}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: home,
    ));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
  }

  Future<void> seedShop() async {
    await setup(BusinessType.generalShop, 'রহিম স্টোর', kind: WorkspaceKind.business);
    for (final p in const [
      Product(id: 'rice', name: 'মিনিকেট চাল', sellingPriceMinor: 7200, costPriceMinor: 6500, category: 'চাল-ডাল'),
      Product(id: 'oil', name: 'সয়াবিন তেল ১ লিটার', sellingPriceMinor: 18500, costPriceMinor: 17000, category: 'তেল'),
      Product(id: 'soap', name: 'লাক্স সাবান', sellingPriceMinor: 6000, costPriceMinor: 5000),
      Product(id: 'salt', name: 'লবণ ১ কেজি', sellingPriceMinor: 4200, costPriceMinor: 3500),
    ]) {
      await store.saveProduct(p);
    }
    await store.saveTransaction(TransactionRecord(
      id: 'sale-00000101',
      type: TransactionType.sale,
      createdAt: now.subtract(const Duration(hours: 1)),
      paymentStatus: PaymentStatus.paid,
      paymentMethod: PaymentMethod.cash,
      paidMinor: 39700,
      lines: const [
        TransactionLine(id: 'a', description: 'মিনিকেট চাল', quantity: 3, sellingPriceMinor: 7200, actualCostMinor: 6500),
        TransactionLine(id: 'b', description: 'সয়াবিন তেল ১ লিটার', quantity: 1, sellingPriceMinor: 18500, actualCostMinor: 17000),
      ],
    ));
    await store.saveTransaction(TransactionRecord(
      id: 'exp-1',
      type: TransactionType.expense,
      createdAt: now.subtract(const Duration(hours: 2)),
      paidMinor: 50000,
      paymentStatus: PaymentStatus.paid,
      lines: const [TransactionLine(id: 'e', description: 'দোকান ভাড়া', quantity: 1, sellingPriceMinor: 50000)],
    ));
  }

  Future<void> seedSchool() async {
    await setup(BusinessType.school, 'আলোর পাঠশালা উচ্চ বিদ্যালয়');
    await institution.saveGroup(const PersonGroup(id: 'g6', name: 'ষষ্ঠ শ্রেণি'));
    await institution.saveGroup(const PersonGroup(id: 'g7', name: 'সপ্তম শ্রেণি'));
    final people = [
      ('rima', 'রিমা আক্তার', '১', 'আব্দুল করিম', 'g6'),
      ('sakib', 'সাকিব হাসান', '২', 'মো. রফিক', 'g6'),
      ('nadia', 'নাদিয়া ইসলাম', '১', 'সেলিনা বেগম', 'g7'),
    ];
    for (final (id, name, roll, guardian, group) in people) {
      await institution.savePerson(Person(
        id: id,
        name: name,
        createdAt: DateTime(2026, 1, 5),
        identifier: roll,
        guardianName: guardian,
        groupId: group,
        phone: '০১৮১২-৩৪৫৬৭৮',
      ));
    }
    await institution.addCharge(Charge(id: 'c1', personId: 'rima', amountMinor: 150000, purpose: 'ডিসেম্বরের একাডেমিক ফি', createdAt: DateTime(2026, 12, 1)));
    await institution.addCollection(Collection(
      id: 'col-000123',
      personId: 'rima',
      amountMinor: 100000,
      purpose: 'ডিসেম্বরের একাডেমিক ফি',
      method: CollectionMethod.mobileFinancialService,
      createdAt: DateTime(2026, 12, 10, 11),
    ));
  }

  testWidgets('welcome', skip: _skip, (tester) async {
    SharedPreferences.setMockInitialValues({});
    final s = InMemoryStore();
    final repository = DefaultBusinessRepository(s);
    services = AppServices(
      store: s,
      repository: repository,
      onboarding: OnboardingService(repository),
      diagnostics: DiagnosticCollector(),
      exportService: DefaultExportService(store: s, reportSource: _Report()),
      diagnosticsReportSource: _Report(),
      shareService: _Share(),
      exportFileAdapter: () async => _Export(),
      appVersionLabel: '0.2.5 (1)',
    );
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SongjogApp(services: services));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/01_welcome.png'));
  });

  testWidgets('shop', skip: _skip, (tester) async {
    await seedShop();
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SongjogApp(services: services));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/02_shop_home.png'));
    services.setThemeMode(ThemeMode.dark);
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/03_shop_home_dark.png'));
  });

  testWidgets('pos', skip: _skip, (tester) async {
    await seedShop();
    await shot(tester, '04_pos', PosScreen(services: services));
  });

  testWidgets('receipts', skip: _skip, (tester) async {
    await seedShop();
    final sale = (await services.repository.getTransactions()).firstWhere((t) => t.type == TransactionType.sale);
    final doc = DocumentContext(profile: await store.loadBusinessProfile(), style: const DocumentStyle(), locale: AppLocale.bangla);
    await shot(
      tester,
      '05_receipt_roll',
      DocumentPreviewScreen(services: services, title: 'রসিদ', filename: 'r', pageSize: roll80, page: SaleReceiptPage(doc: doc, record: sale)),
    );
    final a4 = DocumentContext(
      profile: doc.profile,
      style: const DocumentStyle(template: DocumentTemplate.modern, receiptPaper: ReceiptPaper.a4, tagline: 'বিশ্বস্ত মুদি দোকান'),
      locale: AppLocale.bangla,
    );
    await shot(
      tester,
      '06_receipt_a4',
      DocumentPreviewScreen(services: services, title: 'রসিদ', filename: 'r', page: SaleReceiptPage(doc: a4, record: sale)),
    );
  });

  testWidgets('school', skip: _skip, (tester) async {
    await seedSchool();
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SongjogApp(services: services));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/07_school_home.png'));
    await shot(
      tester,
      '08_person',
      PersonDetailScreen(services: services, workspace: WorkspaceProfileRegistry.education, personId: 'rima'),
    );
  });

  testWidgets('school documents', skip: _skip, (tester) async {
    await seedSchool();
    final profile = await store.loadBusinessProfile();
    const style = DocumentStyle(tagline: 'ইআইআইএন ১০৮২৪৫', signatoryName: 'মো. আব্দুল হালিম', signatoryTitle: 'প্রধান শিক্ষক');
    final doc = DocumentContext(profile: profile, style: style, locale: AppLocale.bangla);
    final rima = (await institution.getPerson('rima'))!;
    final cert = IssuedCertificate(
      id: 'c',
      personId: 'rima',
      kind: CertificateKind.testimonial,
      serial: '২০২৬/০০০৭',
      issuedOn: now,
      text: [
        '', '', '', '', '',
        'এই মর্মে প্রত্যয়ন করা যাচ্ছে যে, রিমা আক্তার, পিতা আব্দুল করিম, এই বিদ্যালয়ের ষষ্ঠ শ্রেণির একজন নিয়মিত শিক্ষার্থী। তার রোল নম্বর ১। আমার জানামতে সে রাষ্ট্র বা সমাজবিরোধী কোনো কাজে জড়িত নয়। তার চরিত্র ও আচরণ সন্তোষজনক।',
        '',
        'আমি তার ভবিষ্যৎ জীবনের সর্বাঙ্গীণ সাফল্য কামনা করি।',
      ].join('\n'),
    );
    await shot(tester, '09_certificate',
        DocumentPreviewScreen(services: services, title: 'প্রত্যয়নপত্র', filename: 'c', page: CertificatePage(certificate: cert, doc: doc)));
    final modern = DocumentContext(profile: profile, style: style.copyWith(template: DocumentTemplate.modern, accent: 0xFF1A4E8A), locale: AppLocale.bangla);
    await shot(tester, '10_certificate_modern',
        DocumentPreviewScreen(services: services, title: 'প্রত্যয়নপত্র', filename: 'c', page: CertificatePage(certificate: cert, doc: modern)));
    final exam = Exam(
      id: 'e1',
      name: 'বার্ষিক পরীক্ষা ২০২৬',
      heldOn: DateTime(2026, 12, 1),
      groupId: 'g6',
      subjects: const [
        ExamSubject(name: 'বাংলা', fullMarks: 100, passMarks: 33),
        ExamSubject(name: 'ইংরেজি', fullMarks: 100, passMarks: 33),
        ExamSubject(name: 'গণিত', fullMarks: 100, passMarks: 33),
        ExamSubject(name: 'বিজ্ঞান', fullMarks: 100, passMarks: 33),
      ],
    );
    final result = computeResults(exam, ['rima'], {
      'rima': {'বাংলা': 85.0, 'ইংরেজি': 78.0, 'গণিত': 92.0, 'বিজ্ঞান': 74.0},
    }).single;
    await shot(tester, '11_marksheet', DocumentPreviewScreen(
      services: services,
      title: 'মার্কশিট',
      filename: 'm',
      page: MarksheetPage(doc: doc, exam: exam, student: rima, result: result, details: const [('শ্রেণি বা ব্যাচ', 'ষষ্ঠ শ্রেণি')]),
    ));
    final collection = (await institution.getLedger('rima')).collections.single;
    await shot(tester, '12_money_receipt', DocumentPreviewScreen(
      services: services,
      title: 'টাকা জমার রসিদ',
      filename: 'mr',
      pageSize: halfA4,
      page: MoneyReceiptPage(
        doc: doc,
        collection: collection,
        person: rima,
        details: const [('রোল নম্বর', '১'), ('শ্রেণি বা ব্যাচ', 'ষষ্ঠ শ্রেণি'), ('অভিভাবকের নাম', 'আব্দুল করিম')],
        balanceAfterMinor: 50000,
      ),
    ));
  });

  testWidgets('clinic', skip: _skip, (tester) async {
    await setup(BusinessType.healthcareInstitution, 'সেবা ক্লিনিক');
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SongjogApp(services: services));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/13_clinic_home.png'));
    final doc = DocumentContext(profile: await store.loadBusinessProfile(), style: const DocumentStyle(), locale: AppLocale.bangla);
    final rx = Prescription(
      id: 'rx',
      personId: 'p',
      issuedAt: now,
      doctor: 'ডা. ফারহানা ইসলাম, এমবিবিএস',
      complaints: 'তিন দিন ধরে জ্বর ও মাথাব্যথা',
      diagnosis: 'ভাইরাল জ্বর',
      advice: 'প্রচুর পানি পান করুন, বিশ্রাম নিন',
      followUpOn: now.add(const Duration(days: 5)),
      items: const [
        PrescriptionItem(medicineName: 'প্যারাসিটামল ৫০০ মিগ্রা', dose: '১+১+১', days: 5, instruction: 'খাবারের পরে'),
        PrescriptionItem(medicineName: 'ওআরএস', dose: 'প্রতিবার পাতলা পায়খানার পর', days: 3),
      ],
    );
    await shot(tester, '14_prescription', DocumentPreviewScreen(
      services: services,
      title: 'প্রেসক্রিপশন',
      filename: 'rx',
      page: PrescriptionPage(
        doc: doc,
        prescription: rx,
        patient: Person(id: 'p', name: 'জামাল উদ্দিন', createdAt: now),
        itemLine: (i) => '${i.dose} · ${i.days} দিন${i.instruction == null ? '' : ' · ${i.instruction}'}',
      ),
    ));
  });

  testWidgets('settings', skip: _skip, (tester) async {
    await seedSchool();
    await shot(tester, '15_settings', SettingsScreen(services: services));
    await shot(tester, '16_document_style', DocumentStyleScreen(services: services));
    await shot(tester, '17_settings_dark', SettingsScreen(services: services), dark: true);
    await shot(
      tester,
      '18_lock',
      LockScreen(lock: services.appLock, locale: AppLocale.bangla, title: 'আলোর পাঠশালা উচ্চ বিদ্যালয়'),
      settle: false,
    );
  });

  testWidgets('english school', skip: _skip, (tester) async {
    await seedSchool();
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SongjogApp(services: services, locale: AppLocale.english));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/19_school_home_english.png'));
  });

  Future<void> seedNonprofit() async {
    await setup(BusinessType.nonprofit, 'আলো ফাউন্ডেশন');
    for (final (id, name, no) in [('m1', 'মো. হাসান আলী', 'আ-০০১'), ('m2', 'সালমা খাতুন', 'আ-০০২'), ('m3', 'রফিকুল ইসলাম', 'আ-০০৩')]) {
      await institution.savePerson(Person(id: id, name: name, createdAt: DateTime(2025, 3, 1), identifier: no, phone: '০১৭১১-২২৩৩৪৪'));
    }
    final at = DateTime(2026, 12, 15, 11);
    await services.org.save(OrgRecord(
        id: 'project-1',
        kind: OrgKind.project,
        at: DateTime(2026, 11, 1),
        data: const {'name': 'শীতবস্ত্র বিতরণ ২০২৬', 'goal_minor': 20000000, 'area': 'কুড়িগ্রাম', 'about': 'উত্তরাঞ্চলের ৫০০ পরিবারকে কম্বল দেওয়া হবে।'}));
    for (final (id, name, amount, project) in [
      ('donation-00000201', 'জনাব আব্দুল মালেক', 5000000, 'project-1'),
      ('donation-00000202', 'নাসরিন আক্তার', 1000000, 'project-1'),
      ('donation-00000203', 'বেনামি দাতা', 250000, null),
    ]) {
      await services.org.save(OrgRecord(
          id: id, kind: OrgKind.donation, at: at, data: {'name': name, 'amount_minor': amount, 'method': 'mobileFinancialService', 'project_id': project}));
    }
    await services.org.save(OrgRecord(
        id: 'spend-1', kind: OrgKind.projectSpend, at: at, data: const {'project_id': 'project-1', 'purpose': '২০০টি কম্বল কেনা', 'amount_minor': 3000000}));
    await services.org.save(OrgRecord(id: 'b1', kind: OrgKind.beneficiary, at: at, data: const {'name': 'জমিলা বেগম', 'project_id': 'project-1'}));
    await services.org.save(OrgRecord(
        id: 'h1', kind: OrgKind.help, at: at, data: const {'project_id': 'project-1', 'beneficiary_id': 'b1', 'what': 'কম্বল', 'quantity': '২টি'}));
  }

  testWidgets('nonprofit', skip: _skip, (tester) async {
    await seedNonprofit();
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SongjogApp(services: services));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/20_nonprofit_home.png'));
    await shot(tester, '21_donations', DonationsScreen(services: services));
    final project = (await services.org.byId('project-1'))!;
    await shot(tester, '22_project', ProjectDetailScreen(services: services, project: project));
    final profile = await store.loadBusinessProfile();
    const style = DocumentStyle(signatoryName: 'মো. হাসান আলী', signatoryTitle: 'সাধারণ সম্পাদক');
    final doc = DocumentContext(profile: profile, style: style, locale: AppLocale.bangla);
    final donation = (await services.org.byId('donation-00000201'))!;
    await shot(tester, '23_donation_receipt', DocumentPreviewScreen(
      services: services,
      title: 'দান রসিদ',
      filename: 'd',
      pageSize: halfA4,
      page: GeneralReceiptPage(
        doc: doc,
        id: donation.id,
        at: donation.at,
        title: 'দান রসিদ',
        receivedFrom: donation.text('name'),
        purpose: 'দান: শীতবস্ত্র বিতরণ ২০২৬',
        method: 'মোবাইল ব্যাংকিং',
        amountMinor: donation.incomeMinor,
      ),
    ));
    final member = (await institution.getPerson('m1'))!;
    await shot(tester, '24_member_card', DocumentPreviewScreen(
      services: services,
      title: 'সদস্য কার্ড',
      filename: 'card',
      pageSize: memberCardSize,
      page: MemberCardPage(doc: doc, person: member),
    ));
  });

  testWidgets('association', skip: _skip, (tester) async {
    await setup(BusinessType.association, 'মিরপুর ব্যবসায়ী সমিতি');
    for (final (id, name) in [('m1', 'মো. কামাল'), ('m2', 'জসিম উদ্দিন'), ('m3', 'শাহানা পারভীন'), ('m4', 'আনোয়ার হোসেন')]) {
      await institution.savePerson(Person(id: id, name: name, createdAt: DateTime(2025, 1, 1)));
    }
    final election = OrgRecord(
      id: 'election-1',
      kind: OrgKind.election,
      at: DateTime(2026, 12, 1),
      data: {
        'title': 'বার্ষিক নির্বাচন ২০২৬',
        'on': '2026-12-20T00:00:00.000',
        'published': true,
        'posts': [
          const ElectionPost(post: 'সভাপতি', candidates: [Candidate(name: 'মো. কামাল', votes: 112), Candidate(name: 'জসিম উদ্দিন', votes: 87)]).toJson(),
          const ElectionPost(post: 'সাধারণ সম্পাদক', candidates: [Candidate(name: 'শাহানা পারভীন', votes: 140), Candidate(name: 'আনোয়ার হোসেন', votes: 59)]).toJson(),
        ],
      },
    );
    await services.org.save(election);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SongjogApp(services: services));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/25_association_home.png'));
    await shot(tester, '26_election', ElectionDetailScreen(services: services, election: election));
    final profile = await store.loadBusinessProfile();
    final doc = DocumentContext(profile: profile, style: const DocumentStyle(), locale: AppLocale.bangla);
    final meeting = OrgRecord(id: 'meeting-1', kind: OrgKind.meeting, at: DateTime(2026, 12, 10), data: const {
      'title': 'কার্যনির্বাহী কমিটির মাসিক সভা',
      'on': '2026-12-10T00:00:00.000',
      'time': 'বিকেল ৪টা',
      'place': 'সমিতির কার্যালয়',
      'chair': 'মো. কামাল',
      'agenda': '১. বার্ষিক বনভোজন\n২. মাসিক চাঁদা আদায়',
      'minutes': 'সভাপতির সভাপতিত্বে সভা শুরু হয়। বিগত সভার কার্যবিবরণী পড়ে শোনানো ও অনুমোদন করা হয়। এরপর আলোচ্যসূচি অনুযায়ী আলোচনা হয়।',
      'decisions': 'বার্ষিক বনভোজন ১০ জানুয়ারি অনুষ্ঠিত হবে\nবকেয়া চাঁদা ৩১ ডিসেম্বরের মধ্যে আদায় করা হবে',
    });
    await shot(tester, '27_minutes', DocumentPreviewScreen(
      services: services,
      title: 'কার্যবিবরণী',
      filename: 'min',
      page: MeetingPage(doc: doc, meeting: meeting, minutes: true, present: const ['মো. কামাল', 'জসিম উদ্দিন', 'শাহানা পারভীন']),
    ));
  });

  testWidgets('shop page and staff', skip: _skip, (tester) async {
    await seedShop();
    await services.staff.saveStaff(StaffMember(id: 's1', name: 'রাকিব হাসান', joinedOn: DateTime(2026, 2, 1), position: 'ক্যাশিয়ার'));
    await shot(tester, '28_staff_access', StaffAccessScreen(services: services, workspace: WorkspaceProfileRegistry.commerce));
    await shot(tester, '29_own_page', Scaffold(
      appBar: AppBar(title: const Text('পেজ দেখুন')),
      body: OwnPageView(
        page: OwnPage(
          tagline: 'ভালো মানের নিত্যপণ্য, ন্যায্য দামে',
          hours: 'প্রতিদিন সকাল ৮টা থেকে রাত ১০টা',
          whatsapp: '০১৭১১০০০০০০',
          mapUrl: 'https://maps.google.com',
          offers: [PageOffer(id: 'o', title: 'শীতের ছাড়', details: 'সব তেলে ৫% কম', until: DateTime(2026, 12, 31))],
          items: const [
            PageItem(id: 'a', name: 'মিনিকেট চাল', priceMinor: 7200, note: 'প্রতি কেজি'),
            PageItem(id: 'b', name: 'সয়াবিন তেল ১ লিটার', priceMinor: 18500),
            PageItem(id: 'c', name: 'লবণ ১ কেজি', priceMinor: 4200),
          ],
        ),
        name: 'রহিম স্টোর',
        accent: const Color(0xFF0B5D57),
        locale: AppLocale.bangla,
        typeLabel: 'মুদি দোকান',
        phone: '০১৭১১-০০০০০০',
        address: 'মিরপুর ১০, ঢাকা',
        now: now,
      ),
    ));
  });

  testWidgets('v1 school additions', skip: _skip, (tester) async {
    await seedSchool();
    await services.saveClassSetup(const ClassSetupBook().withGroup(
      'g6',
      const GroupSetup(seats: 40, teacher: 'ফারহানা ইয়াসমিন', room: '২০১', subjects: [
        ExamSubject(name: 'বাংলা', fullMarks: 100, passMarks: 33),
        ExamSubject(name: 'ইংরেজি', fullMarks: 100, passMarks: 33),
        ExamSubject(name: 'গণিত', fullMarks: 100, passMarks: 33),
      ]),
    ));
    await shot(tester, '30_group_setup', GroupSetupScreen(services: services, group: const PersonGroup(id: 'g6', name: 'ষষ্ঠ শ্রেণি')));
    final exam = Exam(
      id: 'e1',
      name: 'বার্ষিক পরীক্ষা ২০২৬',
      heldOn: DateTime(2026, 12, 1),
      groupId: 'g6',
      subjects: const [
        ExamSubject(name: 'বাংলা', fullMarks: 100, passMarks: 33),
        ExamSubject(name: 'ইংরেজি', fullMarks: 100, passMarks: 33),
        ExamSubject(name: 'গণিত', fullMarks: 100, passMarks: 33),
      ],
    );
    final students = await institution.getPeople(groupId: 'g6');
    final results = computeResults(exam, students.map((p) => p.id), {
      'rima': {'বাংলা': 85.0, 'ইংরেজি': 78.0, 'গণিত': 92.0},
      'sakib': {'বাংলা': 64.0, 'ইংরেজি': 28.0, 'গণিত': 71.0},
    });
    final doc = DocumentContext(profile: await store.loadBusinessProfile(), style: const DocumentStyle(), locale: AppLocale.bangla);
    await shot(tester, '31_result_sheet', DocumentPreviewScreen(
      services: services,
      title: 'ফলাফল তালিকা',
      filename: 'rs',
      pageSize: resultSheetSize,
      page: ResultSheetPage(doc: doc, exam: exam, students: students, results: results, groupName: 'ষষ্ঠ শ্রেণি'),
    ));
    await shot(tester, '32_admit_cards', DocumentPreviewScreen(
      services: services,
      title: 'প্রবেশপত্র',
      filename: 'ac',
      pageSize: const Size(595, double.infinity),
      page: AdmitCardsPage(doc: doc, exam: exam, students: students, groupName: 'ষষ্ঠ শ্রেণি'),
    ));
    final rima = students.firstWhere((p) => p.id == 'rima');
    await shot(tester, '33_student_id_card', DocumentPreviewScreen(
      services: services,
      title: 'শিক্ষার্থী পরিচয়পত্র',
      filename: 'id',
      pageSize: memberCardSize,
      page: MemberCardPage(
        doc: doc,
        person: rima,
        title: 'শিক্ষার্থী পরিচয়পত্র',
        numberLabel: 'রোল নম্বর',
        sinceLabel: 'ভর্তি',
        extra: const [('শ্রেণি বা ব্যাচ', 'ষষ্ঠ শ্রেণি'), ('অভিভাবকের নাম', 'আব্দুল করিম')],
      ),
    ));
    const quiz = CourseLesson(
      id: 'l3',
      title: 'ভগ্নাংশ যাচাই',
      kind: LessonKind.quiz,
      questions: [
        QuizQuestion(question: '১/২ + ১/৪ = ?', options: ['৩/৪', '২/৬', '১/৮'], answer: 0),
        QuizQuestion(question: '৩/৫-এর দ্বিগুণ কত?', options: ['৬/১০', '৬/৫', '৩/১০'], answer: 1),
      ],
    );
    final course = LocalCourse(
      id: 'c1',
      title: 'ভগ্নাংশ সহজে শিখি',
      createdAt: now,
      summary: 'ষষ্ঠ শ্রেণির ভগ্নাংশ অধ্যায় ভিডিও, নোট ও কুইজে।',
      teacher: 'ফারহানা ইয়াসমিন',
      groupId: 'g6',
      lessons: const [
        CourseLesson(id: 'l1', title: 'ভগ্নাংশ কী', kind: LessonKind.video, url: 'https://youtu.be/abcdefghijk', minutes: 12),
        CourseLesson(id: 'l2', title: 'যোগ ও বিয়োগ', kind: LessonKind.text, body: 'হর সমান করে লব যোগ করতে হয়।', minutes: 8),
        quiz,
      ],
    );
    await services.saveCourses(const CourseBook().withCourse(course).markDone('c1', 'rima', 'l1', true).markDone('c1', 'rima', 'l2', true));
    await shot(tester, '34_lms_home', LocalCoursesScreen(services: services));
    await shot(tester, '35_lms_course', LocalCourseScreen(services: services, courseId: 'c1'));
    await shot(tester, '36_lms_quiz', QuizScreen(services: services, course: course, lesson: quiz, person: rima));
  });

  testWidgets('v1 hospital additions', skip: _skip, (tester) async {
    await setup(BusinessType.healthcareInstitution, 'সেবা হাসপাতাল');
    await institution.savePerson(Person(id: 'p1', name: 'জামাল উদ্দিন', createdAt: now));
    await institution.savePerson(Person(id: 'p2', name: 'সালমা খাতুন', createdAt: now));
    var ward = const WardBook();
    for (final (id, label, wardName, rent, kind) in const [
      ('b1', 'শয্যা ১', 'পুরুষ ওয়ার্ড', 50000, BedKind.general),
      ('b2', 'শয্যা ২', 'পুরুষ ওয়ার্ড', 50000, BedKind.general),
      ('b3', 'শয্যা ৩', 'পুরুষ ওয়ার্ড', 50000, BedKind.general),
      ('c1', 'কেবিন ১', 'কেবিন', 250000, BedKind.cabin),
      ('c2', 'কেবিন ২', 'কেবিন', 250000, BedKind.cabin),
      ('i1', 'আইসিইউ ১', 'আইসিইউ', 1000000, BedKind.icu),
    ]) {
      ward = ward.withBed(Bed(id: id, label: label, ward: wardName, dailyMinor: rent, kind: kind));
    }
    ward = ward
        .withAdmission(Admission(id: 'a1', bedId: 'b2', personId: 'p1', admittedAt: now.subtract(const Duration(days: 2)), dailyMinor: 50000))
        .withAdmission(Admission(id: 'a2', bedId: 'c1', personId: 'p2', admittedAt: now.subtract(const Duration(hours: 5)), dailyMinor: 250000))
        .withTrip(AmbulanceTrip(id: 't1', personId: 'p1', at: now.subtract(const Duration(days: 2)), from: 'মিরপুর ১২', to: 'সেবা হাসপাতাল', feeMinor: 120000, vehicle: 'ঢাকা মেট্রো ছ ১১-২২৩৩'));
    await services.saveWard(ward);
    await shot(tester, '37_bed_board', BedBoardScreen(services: services, workspace: WorkspaceProfileRegistry.healthcare, clock: () => now));
    await shot(tester, '38_ambulance', AmbulanceScreen(services: services, workspace: WorkspaceProfileRegistry.healthcare));
    await shot(tester, '39_workspace_picker', const WorkspacePickerScreen());
  });
}

