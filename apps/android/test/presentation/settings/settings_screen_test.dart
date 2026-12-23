import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/app/theme_preference.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/models/customer.dart';
import 'package:songjog/domain/models/product.dart';
import 'package:songjog/domain/models/transaction.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_event.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/main.dart';
import 'package:songjog/presentation/settings/settings_screen.dart';

class _FakeExportAdapter implements ExportFileAdapter {
  ExportPayload? lastPayload;
  String? lastPath;

  @override
  Future<String> save(ExportPayload payload) async {
    lastPayload = payload;
    lastPath = 'memory:/${payload.filename}';
    return lastPath!;
  }

  @override
  Future<void> share(ExportPayload payload) async {}
}

class _RecordingShareService implements ShareService {
  final List<({String path, String mimeType, String? title})> calls = [];

  bool succeed = true;

  @override
  Future<bool> shareFile({
    required String path,
    required String mimeType,
    String? title,
  }) async {
    calls.add((path: path, mimeType: mimeType, title: title));
    return succeed;
  }
}

class _ThrowingStore implements LocalStore {
  @override
  Future<void> saveBusinessProfile(BusinessProfile profile) async =>
      throw StateError('disk failure');

  @override
  Future<BusinessProfile?> loadBusinessProfile() async =>
      throw StateError('disk failure');

  @override
  Future<void> saveTransaction(TransactionRecord transaction) async {}

  @override
  Future<List<TransactionRecord>> loadTransactions() async =>
      throw StateError('disk failure');

  @override
  Future<void> saveCustomer(Customer customer) async =>
      throw StateError('disk failure');

  @override
  Future<void> deleteCustomer(String id) async =>
      throw StateError('disk failure');

  @override
  Future<List<Customer>> getCustomers() async =>
      throw StateError('disk failure');

  @override
  Future<Customer?> getCustomer(String id) async =>
      throw StateError('disk failure');

  @override
  Future<void> saveProduct(Product product) async =>
      throw StateError('disk failure');

  @override
  Future<void> deleteProduct(String id) async =>
      throw StateError('disk failure');

  @override
  Future<List<Product>> getProducts() async =>
      throw StateError('disk failure');

  @override
  Future<Product?> getProduct(String id) async =>
      throw StateError('disk failure');

  @override
  Future<Map<String, dynamic>> getFinancialSummary({
    DateTime? from,
    DateTime? to,
  }) async =>
      throw StateError('disk failure');
}

class _FixedReportSource implements DiagnosticReportSource {
  @override
  DiagnosticReport build() {
    return DiagnosticReport(
      appVersion: '0.1.0',
      buildNumber: '1',
      platform: 'android',
      deviceModel: 'test-device',
      osVersion: '16',
      locale: 'bn',
      runtimeMode: 'test',
      events: [
        DiagnosticEvent(
          timestamp: DateTime.utc(2026, 8, 26, 9),
          level: 'info',
          message: 'app started',
          category: 'lifecycle',
        ),
      ],
    );
  }
}

void main() {
  _FakeExportAdapter exportAdapter = _FakeExportAdapter();
  late InMemoryStore store;
  late DiagnosticCollector collector;
  late _RecordingShareService shareService;
  late AppServices services;

  Future<AppServices> buildServices({bool seedWorkspace = true}) async {
    store = InMemoryStore();
    if (seedWorkspace) {
    await store.saveBusinessProfile(const BusinessProfile(
      id: 'p1',
      name: 'Test Business',
      workspaceKind: WorkspaceKind.business,
      businessType: BusinessType.retail,
    ));
    await store.saveTransaction(TransactionRecord(
      id: 't1',
      type: TransactionType.sale,
      createdAt: DateTime(2026, 8, 26),
      paymentStatus: PaymentStatus.paid,
      paidMinor: 1000,
      lines: const [
        TransactionLine(
          id: 'l1',
          description: 'Item',
          quantity: 1,
          sellingPriceMinor: 1000,
        ),
      ],
    ));
    }
    collector = DiagnosticCollector();
    shareService = _RecordingShareService();
    final repository = DefaultBusinessRepository(store);
    services = AppServices(
      store: store,
      repository: repository,
      onboarding: OnboardingService(repository),
      diagnostics: collector,
      exportService: DefaultExportService(
        store: store,
        reportSource: _FixedReportSource(),
      ),
      diagnosticsReportSource: _FixedReportSource(),
      shareService: shareService,
      exportFileAdapter: () async => exportAdapter,
      appVersionLabel: '0.1.0 (1)',
    );
    return services;
  }

  setUp(() async {
    // Settings now open with the account and organization parts; a tall
    // screen keeps the app part in view without scrolling.
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.implicitView!;
    view.physicalSize = const Size(1080, 4800);
    view.devicePixelRatio = 2;
    addTearDown(view.reset);
    await buildServices();
  });

  // A pre-existing workspace opens the app directly on the workspace home
  // (no welcome page), from which settings remain reachable.
  testWidgets('settings are reachable from the workspace home',
      (tester) async {
    await tester.pumpWidget(SongjogApp(services: services));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(AppText.get(AppLocale.bangla, 'settings')));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text(AppText.get(AppLocale.bangla, 'settings_title')),
        findsOneWidget);
  });

  testWidgets('export controls are visible with their labels', (tester) async {
    await tester.pumpWidget(SongjogApp(services: services));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(AppText.get(AppLocale.bangla, 'settings')));
    await tester.pumpAndSettle();

    expect(
      find.text(AppText.get(AppLocale.bangla, 'export_my_data')),
      findsOneWidget,
    );
    expect(
      find.text(AppText.get(AppLocale.bangla, 'export_diagnostics')),
      findsOneWidget,
    );
  });

  testWidgets('user-data export saves a file and shows the success state',
      (tester) async {
    await tester.pumpWidget(SongjogApp(services: services));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(AppText.get(AppLocale.bangla, 'settings')));
    await tester.pumpAndSettle();

    await tester.tap(
      find.text(AppText.get(AppLocale.bangla, 'export_my_data')),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppText.get(AppLocale.bangla, 'export_saved')),
        findsOneWidget);

    final payload = exportAdapter.lastPayload;
    expect(payload, isNotNull);
    expect(payload!.filename, startsWith('songjog_data_'));
    expect(payload.filename, endsWith('.json'));
    expect(payload.mimeType, 'application/json');
    expect(payload.content, contains('Test Business'));
    expect(payload.content, contains('"t1"'));

    final exportEvents = collector.events
        .where((e) => e.category == 'export' && e.level == 'info')
        .toList();
    expect(exportEvents, isNotEmpty);
  });

  testWidgets('share action hands the saved file to the share service',
      (tester) async {
    await tester.pumpWidget(SongjogApp(services: services));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(AppText.get(AppLocale.bangla, 'settings')));
    await tester.pumpAndSettle();

    await tester.tap(
      find.text(AppText.get(AppLocale.bangla, 'export_my_data')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppText.get(AppLocale.bangla, 'share')));
    await tester.pumpAndSettle();

    expect(shareService.calls, hasLength(1));
    expect(shareService.calls.single.mimeType, 'application/json');
    expect(shareService.calls.single.path, exportAdapter.lastPath);
    expect(shareService.calls.single.title, exportAdapter.lastPayload!.filename);
  });

  testWidgets('diagnostic export produces a diagnostic payload', (tester) async {
    await tester.pumpWidget(SongjogApp(services: services));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(AppText.get(AppLocale.bangla, 'settings')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text(AppText.get(AppLocale.bangla, 'export_diagnostics')));
    await tester.tap(
      find.text(AppText.get(AppLocale.bangla, 'export_diagnostics')),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppText.get(AppLocale.bangla, 'export_saved')),
        findsOneWidget);

    final payload = exportAdapter.lastPayload!;
    expect(payload.filename, startsWith('songjog_diagnostics_'));
    final content = payload.content;
    expect(content, contains('"kind": "diagnostic"'));
    expect(content, contains('"app_version": "0.1.0"'));
    expect(content, contains('app started'));
  });

  testWidgets('language options are visible and reachable', (tester) async {
    await tester.pumpWidget(SongjogApp(services: services));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(AppText.get(AppLocale.bangla, 'settings')));
    await tester.pumpAndSettle();

    expect(find.text(AppText.get(AppLocale.bangla, 'language')), findsOneWidget);
    expect(
      find.text(AppText.get(AppLocale.bangla, 'language_bangla')),
      findsOneWidget,
    );
    expect(
      find.text(AppText.get(AppLocale.bangla, 'language_english')),
      findsOneWidget,
    );
  });

  for (final locale in AppLocale.values) {
    testWidgets('appearance changes immediately and persists in ${locale.name}', (tester) async {
      tester.view.physicalSize = const Size(1080, 4800);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(SongjogApp(services: services, locale: locale));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(AppText.get(locale, 'settings')));
      await tester.pumpAndSettle();
      for (final entry in [
        (key: 'theme_dark', mode: ThemeMode.dark, brightness: Brightness.dark),
        (key: 'theme_light', mode: ThemeMode.light, brightness: Brightness.light),
      ]) {
        final option = find.text(AppText.get(locale, entry.key));
        await tester.ensureVisible(option);
        await tester.pumpAndSettle();
        await tester.tap(option);
        await tester.pumpAndSettle();
        expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, entry.mode);
        expect(Theme.of(tester.element(option)).brightness, entry.brightness);
        expect(await ThemePreference.load(), entry.mode);
      }
      final system = find.text(AppText.get(locale, 'theme_system'));
      await tester.ensureVisible(system);
      await tester.pumpAndSettle();
      await tester.tap(system);
      await tester.pumpAndSettle();
      expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.system);
      expect(await ThemePreference.load(), ThemeMode.system);
    });
  }

  for (final reportLocale in AppLocale.values) {
    testWidgets('support summary can be reviewed, copied and shared in ${reportLocale.name}', (tester) async {
      String? clipboardText;
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await tester.pumpWidget(SongjogApp(services: services, locale: reportLocale));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(AppText.get(reportLocale, 'settings')));
      await tester.pumpAndSettle();
      final entry = find.text(AppText.get(reportLocale, 'support_report_title'));
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.text(AppText.get(reportLocale, 'support_report_privacy')), findsOneWidget);
      expect(shareService.calls, isEmpty);
      final report = tester.widget<SelectableText>(find.byType(SelectableText)).data!;
      expect(report, contains('test-device'));
      expect(report, contains('build_revision'));
      expect(report, isNot(contains('app started')));
      final copy = find.text(AppText.get(reportLocale, 'support_copy'));
      await tester.ensureVisible(copy);
      await tester.pumpAndSettle();
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(clipboardText, report);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      final share = find.text(AppText.get(reportLocale, 'support_share'));
      await tester.ensureVisible(share);
      await tester.pumpAndSettle();
      await tester.tap(share);
      await tester.pumpAndSettle();
      expect(shareService.calls, hasLength(1));
      expect(exportAdapter.lastPayload!.content, report);
      expect(exportAdapter.lastPayload!.filename, startsWith('songjog_support_'));
      expect(shareService.calls.single.mimeType, 'application/json');
    });
  }

  testWidgets('language changes live in settings and workspace and persists', (tester) async {
    SharedPreferences.setMockInitialValues({'songjog_locale': 'english'});
    final initial = await loadSavedLocale();
    expect(initial, AppLocale.english);
    await tester.pumpWidget(SongjogApp(services: services, locale: initial));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(AppText.get(AppLocale.english, 'settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppText.get(AppLocale.english, 'language_bangla')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text(AppText.get(AppLocale.bangla, 'settings_title')), findsOneWidget);
    expect(services.currentLocale, AppLocale.bangla);
    expect(await loadSavedLocale(), AppLocale.bangla);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byTooltip(AppText.get(AppLocale.bangla, 'settings')), findsOneWidget);
    await tester.tap(find.byTooltip(AppText.get(AppLocale.bangla, 'settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppText.get(AppLocale.bangla, 'language_english')));
    await tester.pumpAndSettle();
    expect(find.text(AppText.get(AppLocale.english, 'settings_title')), findsOneWidget);
    expect(await loadSavedLocale(), AppLocale.english);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byTooltip(AppText.get(AppLocale.english, 'settings')), findsOneWidget);
  });

  testWidgets('language updates workspace route created by onboarding', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await loadSavedLocale();
    await buildServices(seedWorkspace: false);
    await tester.pumpWidget(SongjogApp(services: services));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppText.get(AppLocale.bangla, 'create_account')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'New workspace');
    await tester.pumpAndSettle();
    final continueButton = find.widgetWithText(FilledButton, AppText.get(AppLocale.bangla, 'continue'));
    await tester.ensureVisible(continueButton);
    expect(tester.widget<FilledButton>(continueButton).onPressed, isNotNull);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(AppText.get(AppLocale.bangla, 'settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppText.get(AppLocale.bangla, 'language_english')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byTooltip(AppText.get(AppLocale.english, 'settings')), findsOneWidget);
    expect(await loadSavedLocale(), AppLocale.english);
  });

  testWidgets('a failing export shows the error state and records it',
      (tester) async {
    // Keep startup readable while injecting a failure into the export path.
    // A profile read failure now correctly blocks onboarding instead.
    final startupStore = InMemoryStore();
    final brokenRepository = DefaultBusinessRepository(startupStore);
    final broken = AppServices(
      store: startupStore,
      repository: brokenRepository,
      onboarding: OnboardingService(brokenRepository),
      diagnostics: collector,
      exportService: DefaultExportService(store: _ThrowingStore()),
      diagnosticsReportSource: _FixedReportSource(),
      shareService: shareService,
      exportFileAdapter: () async => exportAdapter,
      appVersionLabel: '0.1.0 (1)',
    );
    await tester.pumpWidget(SongjogApp(services: broken));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(AppText.get(AppLocale.bangla, 'settings')));
    await tester.pumpAndSettle();

    await tester.tap(
      find.text(AppText.get(AppLocale.bangla, 'export_my_data')),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining(AppText.get(AppLocale.bangla, 'export_failed')),
        findsOneWidget);

    final errors = collector.events
        .where((e) => e.category == 'export' && e.level == 'error')
        .toList();
    expect(errors, isNotEmpty);
    expect(errors.last.message, 'export failed');
  });
}
