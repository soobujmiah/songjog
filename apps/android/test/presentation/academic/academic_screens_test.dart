import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/institution/academic_repository.dart';
import 'package:songjog/data/institution/institution_repository.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/academic_records.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/models/institution_records.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/common/ui_kit.dart';
import 'package:songjog/presentation/documents/academic_documents.dart';
import 'package:songjog/presentation/academic/certificate_screens.dart';
import 'package:songjog/presentation/academic/exam_screens.dart';
import 'package:songjog/presentation/academic/notice_board_screen.dart';
import 'package:songjog/presentation/academic/routine_screen.dart';
import 'package:songjog/presentation/institution/group_setup_screen.dart';
import 'package:songjog/presentation/lms/local_courses_screen.dart';
import 'package:songjog/presentation/lms/lesson_media.dart';
import 'package:songjog/presentation/institution/dues_list_screen.dart';
import 'package:songjog/presentation/institution/bulk_charge_screen.dart';
import 'package:songjog/presentation/academic/calendar_screen.dart';
import 'package:songjog/domain/models/holidays.dart';
import 'package:songjog/application/member/member_pass_builder.dart';
import 'package:songjog/domain/models/standing_discount.dart';
import 'package:songjog/domain/workspace/workspace_profile.dart';

class _MemoryExportAdapter implements ExportFileAdapter {
  final saved = <ExportPayload>[];

  @override
  Future<String> save(ExportPayload payload) async {
    saved.add(payload);
    return 'memory:/${payload.filename}';
  }

  @override
  Future<void> share(ExportPayload payload) async {}
}

class _RecordingShareService implements ShareService {
  final paths = <String>[];

  @override
  Future<bool> shareFile({required String path, required String mimeType, String? title}) async {
    paths.add(path);
    return true;
  }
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
  late InMemoryInstitutionRepository institution;
  late InMemoryAcademicRepository academic;
  late _MemoryExportAdapter exports;
  late _RecordingShareService shares;

  setUp(() async {
    final store = InMemoryStore();
    final repository = DefaultBusinessRepository(store);
    institution = InMemoryInstitutionRepository();
    academic = InMemoryAcademicRepository();
    exports = _MemoryExportAdapter();
    shares = _RecordingShareService();
    services = AppServices(
      store: store,
      repository: repository,
      onboarding: OnboardingService(repository),
      diagnostics: DiagnosticCollector(),
      exportService: DefaultExportService(store: store, reportSource: _FixedReportSource()),
      diagnosticsReportSource: _FixedReportSource(),
      shareService: shares,
      exportFileAdapter: () async => exports,
      appVersionLabel: '0.1.0 (1)',
      institution: institution,
      academic: academic,
    );
    await store.saveBusinessProfile(const BusinessProfile(
      id: 'p1',
      name: 'আলোর পাঠশালা',
      workspaceKind: WorkspaceKind.institution,
      businessType: BusinessType.school,
    ));
    await institution.saveGroup(const PersonGroup(id: 'g6', name: 'ষষ্ঠ শ্রেণি'));
    await institution.savePerson(Person(
      id: 'rima',
      name: 'রিমা',
      createdAt: DateTime(2026, 1, 1),
      groupId: 'g6',
      guardianName: 'করিম',
      identifier: '১২',
    ));
    await institution.savePerson(Person(id: 'sakib', name: 'সাকিব', createdAt: DateTime(2026, 1, 1), groupId: 'g6'));
  });

  Future<void> pump(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(MaterialApp(home: screen));
    await tester.pumpAndSettle();
  }

  testWidgets('a notice is written once and shows on the board', (tester) async {
    await pump(tester, NoticeBoardScreen(services: services, locale: locale));
    expect(find.text(t('notices_empty')), findsOneWidget);

    await tester.tap(find.text(t('notice_new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, t('notice_title')), 'শীতকালীন ছুটি');
    await tester.enterText(find.widgetWithText(TextField, t('notice_body')), '২৫ ডিসেম্বর স্কুল বন্ধ থাকবে।');
    await tester.ensureVisible(find.text(t('save')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('save')));
    await tester.pumpAndSettle();

    expect(find.text('শীতকালীন ছুটি'), findsOneWidget);
    expect((await academic.getNotices()).single.groupId, isNull);
  });

  testWidgets('the routine lists a class period by weekday', (tester) async {
    await academic.saveRoutineSlot(const RoutineSlot(
      id: 's1',
      groupId: 'g6',
      weekday: DateTime.saturday,
      startMinute: 600,
      endMinute: 645,
      subject: 'গণিত',
    ));
    await pump(tester, RoutineScreen(services: services, locale: locale));
    expect(find.text(t('weekday_6')), findsOneWidget);
    expect(find.text('গণিত'), findsOneWidget);
  });

  testWidgets('entering marks gives GPA, grade and merit position; the marksheet shares', (tester) async {
    final exam = Exam(
      id: 'e1',
      name: 'অর্ধবার্ষিক',
      heldOn: DateTime(2026, 6, 1),
      groupId: 'g6',
      subjects: const [
        ExamSubject(name: 'বাংলা', fullMarks: 100, passMarks: 33),
        ExamSubject(name: 'গণিত', fullMarks: 100, passMarks: 33),
      ],
    );
    await academic.saveExam(exam);
    await pump(tester, ExamResultScreen(services: services, locale: locale, exam: exam));
    expect(find.text(t('exam_no_marks_yet')), findsNWidgets(2));

    await tester.tap(find.text('রিমা'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'বাংলা'), '৮৫');
    await tester.enterText(find.widgetWithText(TextField, 'গণিত'), '72');
    await tester.tap(find.text(t('save')));
    await tester.pumpAndSettle();

    expect(await academic.getMarks('e1'), {
      'rima': {'বাংলা': 85.0, 'গণিত': 72.0},
    });
    final summary = '${t('gpa')} ${formatGpa(4.5, locale)} · A · ${t('merit_position').replaceFirst('{n}', '১')}';
    expect(find.text(summary), findsOneWidget);

    await tester.tap(find.byTooltip(t('marksheet')).first);
    await tester.pumpAndSettle();
    expect(find.byType(MarksheetScreen), findsOneWidget);
    await tester.tap(find.byTooltip(t('share_print')));
    await tester.pumpAndSettle();
    expect(find.byType(MarksheetPage), findsOneWidget);
    expect(find.text('আলোর পাঠশালা'), findsOneWidget);
    expect(find.textContaining('রিমা'), findsWidgets);
    expect(find.byKey(const Key('document_share_pdf')), findsOneWidget);
  });

  testWidgets('marks above the full marks are refused', (tester) async {
    final exam = Exam(
      id: 'e2',
      name: 'বার্ষিক',
      heldOn: DateTime(2026, 12, 1),
      groupId: 'g6',
      subjects: const [ExamSubject(name: 'বাংলা', fullMarks: 50, passMarks: 17)],
    );
    await academic.saveExam(exam);
    await pump(tester, ExamResultScreen(services: services, locale: locale, exam: exam));
    await tester.tap(find.text('সাকিব'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'বাংলা'), '60');
    await tester.tap(find.text(t('save')));
    await tester.pumpAndSettle();

    expect(find.text(t('marks_out_of_range').replaceFirst('{subject}', 'বাংলা')), findsOneWidget);
    expect(await academic.getMarks('e2'), isEmpty);
  });

  testWidgets('a testimonial is issued with a serial and the guardian name', (tester) async {
    await pump(tester, CertificateListScreen(services: services, locale: locale));
    await tester.tap(find.text(t('certificate_issue')));
    await tester.pumpAndSettle();
    expect(find.textContaining('করিম'), findsOneWidget);

    final issueButton = find.widgetWithText(FilledButton, t('certificate_issue'));
    await tester.ensureVisible(issueButton);
    await tester.pumpAndSettle();
    await tester.tap(issueButton);
    await tester.pumpAndSettle();

    final issued = (await academic.getCertificates()).single;
    expect(issued.personId, 'rima');
    expect(issued.serial, '${DateTime.now().year}/0001');
    expect(issued.text, contains(issued.serial));
    expect(issued.text, contains('আলোর পাঠশালা'));
    expect(find.byType(CertificateViewScreen), findsOneWidget);
  });

  testWidgets('a class keeps seats and subjects, and new exams start from them', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await pump(tester, GroupSetupScreen(services: services, locale: locale, group: const PersonGroup(id: 'g6', name: 'ষষ্ঠ শ্রেণি')));
    await tester.enterText(find.byKey(const Key('group_seats')), '২');
    await tester.tap(find.byKey(const Key('group_add_subject')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('group_subject_0')), 'বিজ্ঞান');
    await tester.tap(find.byKey(const Key('group_setup_save')));
    await tester.pumpAndSettle();
    final setup = (await services.classSetup()).group('g6');
    expect(setup.seats, 2);
    expect(setup.subjects.single.name, 'বিজ্ঞান');
    expect(find.text(t('seats_full')), findsOneWidget);

    await pump(tester, ExamFormScreen(services: services, locale: locale, groups: const [PersonGroup(id: 'g6', name: 'ষষ্ঠ শ্রেণি')]));
    expect(find.widgetWithText(TextField, 'বিজ্ঞান'), findsOneWidget);
  });

  testWidgets('the whole class result sheet opens from the results', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final exam = Exam(
      id: 'e9',
      name: 'বার্ষিক',
      heldOn: DateTime(2026, 11, 1),
      groupId: 'g6',
      subjects: const [ExamSubject(name: 'বাংলা', fullMarks: 100, passMarks: 33)],
    );
    await academic.saveExam(exam);
    await academic.saveMarks('e9', 'rima', {'বাংলা': 85});
    await academic.saveMarks('e9', 'sakib', {'বাংলা': 20});
    await pump(tester, ExamResultScreen(services: services, locale: locale, exam: exam));
    await tester.tap(find.byKey(const Key('exam_result_sheet')));
    await tester.pumpAndSettle();
    expect(find.byType(ResultSheetPage), findsOneWidget);
    expect(find.text('রিমা'), findsWidgets);
    expect(find.text('সাকিব'), findsWidgets);
  });

  testWidgets('a course with a quiz is made, taken and finished on the phone', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await pump(tester, LocalCoursesScreen(services: services, locale: locale));
    expect(find.text(t('lms_empty')), findsOneWidget);
    await tester.tap(find.byKey(const Key('lms_add_course')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('lms_course_title')), 'গণিত ক্লাব');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lms_course_save')));
    await tester.pumpAndSettle();
    expect(find.byType(LocalCourseScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('lms_add_lesson')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('lms_kind_quiz')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('lms_lesson_title')), 'যোগ');
    await tester.tap(find.byKey(const Key('lms_add_question')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('lms_question_0')), '২+২ = ?');
    await tester.enterText(find.byKey(const Key('lms_option_0_0')), '৩');
    await tester.enterText(find.byKey(const Key('lms_option_0_1')), '৪');
    await tester.tap(find.byKey(const Key('lms_answer_0_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lms_lesson_save')));
    await tester.pumpAndSettle();
    final course = (await services.courses()).courses.single;
    expect(course.lessons.single.questions.single.answer, 1);

    await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.text(t('lms_tab_learners'))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lms_learner_rima')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('lms_take_quiz_${course.lessons.single.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lms_q0_o1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lms_quiz_submit')));
    await tester.pumpAndSettle();
    expect(find.text(t('lms_quiz_passed')), findsOneWidget);
    expect((await services.courses()).of(course.id, 'rima').completed(course), isTrue);
  });

  testWidgets('the dues list shows who owes and opens one message for everyone', (tester) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    addTearDown(LessonMedia.resetForTests);
    final opened = <Uri>[];
    LessonMedia.openLink = (uri) async {
      opened.add(uri);
      return true;
    };
    await institution.savePerson(Person(id: 'rima', name: 'রিমা', createdAt: DateTime(2026, 1, 1), groupId: 'g6', phone: '০১৭১১০০০০০০'));
    await institution.addCharge(Charge(id: 'c1', personId: 'rima', amountMinor: 50000, purpose: 'ফি', createdAt: DateTime(2026, 12, 1)));
    await pump(tester, DuesListScreen(services: services, workspace: WorkspaceProfileRegistry.education, locale: locale));
    expect(find.byKey(const Key('dues_rima')), findsOneWidget);
    expect(find.byKey(const Key('dues_sakib')), findsNothing);
    await tester.tap(find.byKey(const Key('dues_remind_all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dues_remind_all_yes')));
    await tester.pumpAndSettle();
    expect(opened.single.toString(), startsWith('sms:01711000000?body='));
  });

  testWidgets('a fee is added to a whole class at once, leaving out anyone unticked', (tester) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await pump(tester, BulkChargeScreen(services: services, workspace: WorkspaceProfileRegistry.education, locale: locale, groupId: 'g6'));
    await tester.enterText(find.byKey(const Key('bulk_charge_purpose')), 'জানুয়ারির বেতন');
    await tester.enterText(find.byKey(const Key('bulk_charge_amount')), '১২০০');
    await tester.pump();
    await tester.tap(find.byKey(const Key('bulk_charge_person_sakib')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('bulk_charge_save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bulk_charge_yes')));
    await tester.pumpAndSettle();
    expect((await institution.getLedger('rima')).charges.single.amountMinor, 120000);
    expect((await institution.getLedger('rima')).charges.single.purpose, 'জানুয়ারির বেতন');
    expect((await institution.getLedger('sakib')).charges, isEmpty);
  });

  testWidgets('the calendar shows classes on school days and none on a day off', (tester) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await academic.saveRoutineSlot(const RoutineSlot(
      id: 'r1', groupId: 'g6', weekday: DateTime.wednesday, startMinute: 600, endMinute: 645, subject: 'গণিত'));
    await services.saveHolidays(HolidayBook([
      Holiday(id: 'h1', title: 'বিজয় দিবস', from: DateTime(2026, 12, 16), to: DateTime(2026, 12, 16)),
    ]));
    await pump(tester, InstitutionCalendarScreen(
      services: services,
      workspace: WorkspaceProfileRegistry.education,
      locale: locale,
      clock: () => DateTime(2026, 12, 9, 9),
    ));
    expect(find.text('গণিত'), findsOneWidget);
    await tester.tap(find.byKey(const Key('calendar_day_16')));
    await tester.pumpAndSettle();
    expect(find.text('বিজয় দিবস'), findsOneWidget);
    expect(find.text('গণিত'), findsNothing);
    expect(find.text(t('calendar_no_classes')), findsOneWidget);
  });

  test('a student pass carries their fees, payments, routine and notices', () async {
    await institution.addCharge(Charge(id: 'c1', personId: 'rima', amountMinor: 200000, purpose: 'ভর্তি ফি', createdAt: DateTime(2026, 1, 2)));
    await institution.addCollection(Collection(
      id: 'p1', personId: 'rima', amountMinor: 50000, purpose: 'ভর্তি ফি', method: CollectionMethod.cash, createdAt: DateTime(2026, 1, 2)));
    await academic.saveRoutineSlot(const RoutineSlot(
      id: 'r1', groupId: 'g6', weekday: DateTime.saturday, startMinute: 600, endMinute: 645, subject: 'গণিত'));
    await academic.saveNotice(Notice(id: 'n1', title: 'অভিভাবক সভা', body: 'শনিবার সকাল ১০টা', publishedAt: DateTime(2026, 12, 20)));
    final pass = (await buildMemberPass(services, 'rima', now: DateTime(2026, 12, 23)))!;
    expect(pass.orgName, 'আলোর পাঠশালা');
    expect(pass.groupName, 'ষষ্ঠ শ্রেণি');
    expect(pass.dueMinor(DateTime(2026, 12, 23)), 150000);
    expect(pass.payments.single.receiptNo, 'p1');
    expect(pass.routine.single.subject, 'গণিত');
    expect(pass.notices.single.title, 'অভিভাবক সভা');
  });

  testWidgets('a whole-class fee takes off a standing scholarship as its own line', (tester) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await services.saveDiscounts(const DiscountBook().set('rima', const StandingDiscount(label: 'মেধা বৃত্তি', percent: 50)));
    await pump(tester, BulkChargeScreen(services: services, workspace: WorkspaceProfileRegistry.education, locale: locale, groupId: 'g6'));
    await tester.enterText(find.byKey(const Key('bulk_charge_purpose')), 'জানুয়ারির বেতন');
    await tester.enterText(find.byKey(const Key('bulk_charge_amount')), '১২০০');
    await tester.pump();
    expect(find.byKey(const Key('bulk_charge_discounts')), findsOneWidget);
    await tester.tap(find.byKey(const Key('bulk_charge_save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bulk_charge_yes')));
    await tester.pumpAndSettle();
    final rima = await institution.getLedger('rima');
    expect(rima.charges.map((c) => c.amountMinor), containsAll([120000, -60000]));
    expect(rima.balanceMinor, 60000);
    expect((await institution.getLedger('sakib')).balanceMinor, 120000);
  });
}
