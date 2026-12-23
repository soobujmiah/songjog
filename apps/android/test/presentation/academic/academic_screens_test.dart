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
}
