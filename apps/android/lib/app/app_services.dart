import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../application/accounts/accounts_service.dart';
import '../application/security/app_lock.dart';
import '../application/auth/auth_service.dart';
import '../application/cash/cash_close_service.dart';
import '../application/staff/staff_service.dart';
import '../application/onboarding/onboarding_service.dart';
import '../data/export/app_diagnostic_report_source.dart';
import '../data/export/local_export_file_adapter.dart';
import '../data/export/share_service.dart';
import '../data/institution/academic_repository.dart';
import '../data/institution/clinical_repository.dart';
import '../data/institution/institution_repository.dart';
import '../data/inventory/inventory_repository.dart';
import '../data/local/in_memory_store.dart';
import '../data/local/persistent_diagnostic_log.dart';
import '../data/local/sqlite_store.dart';
import '../data/local/workspace_settings.dart';
import '../data/remote/api_client.dart';
import '../data/remote/google_sign_in_identity.dart';
import '../data/repositories/business_repository.dart';
import '../data/loyalty/loyalty_repository.dart';
import '../data/organization/org_repository.dart';
import '../data/settings/change_log.dart';
import '../domain/models/loyalty.dart';
import '../domain/models/class_setup.dart';
import '../domain/models/local_course.dart';
import '../domain/models/ward.dart';
import '../domain/models/fee_heads.dart';
import '../domain/models/holidays.dart';
import '../domain/models/doctors.dart';
import '../domain/models/grading_scale.dart';
import '../domain/models/standing_discount.dart';
import 'theme_design.dart';
import '../domain/models/person_extra.dart';
import '../domain/models/personal_book.dart';
import '../domain/workspace/workspace_profile.dart';
import '../domain/models/own_page.dart';
import '../application/security/staff_session.dart';
import '../data/settings/key_value_settings.dart';
import '../domain/models/document_style.dart';
import '../data/cash/cash_close_repository.dart';
import '../data/staff/staff_repository.dart';
import '../domain/services/diagnostic_collector.dart';
import '../domain/services/diagnostic_store.dart';
import '../domain/services/export_payload.dart';
import '../domain/services/export_service_impl.dart';
import '../l10n/app_text.dart';

/// Indicates that durable business data could not be opened. The cause is not
/// exposed in UI; startup fails closed rather than accepting volatile writes.
class StorageUnavailableException implements Exception {
  const StorageUnavailableException();
}

/// Composition root: constructs and owns the application's services.
///
/// [create] performs real platform wiring (SQLite, path_provider,
/// package/device info). Tests construct [AppServices] directly with fakes
/// and temporary paths.
class AppServices {
  AppServices({
    required this.store,
    required this.repository,
    required this.onboarding,
    required this.diagnostics,
    required this.exportService,
    required this.diagnosticsReportSource,
    required this.shareService,
    required this.exportFileAdapter,
    required this.appVersionLabel,
    AppLocale locale = AppLocale.bangla,
    InstitutionRepository? institution,
    AcademicRepository? academic,
    ClinicalRepository? clinical,
    InventoryRepository? inventory,
    StaffRepository? staff,
    CashCloseRepository? cashCloses,
    KeyValueSettings? keyValues,
    ChangeLog? changeLog,
    LoyaltyRepository? loyalty,
    OrgRepository? org,
    AppLock? appLock,
    WorkspaceSettings? settings,
    ApiClient? api,
    AuthService? auth,
  })  : institution = institution ?? InMemoryInstitutionRepository(),
        academic = academic ?? InMemoryAcademicRepository(),
        _clinical = clinical,
        inventory = inventory ?? InMemoryInventoryRepository(),
        staff = staff ?? InMemoryStaffRepository(),
        cashCloses = cashCloses ?? InMemoryCashCloseRepository(),
        keyValues = keyValues ?? InMemoryKeyValueSettings(),
        changeLog = changeLog ?? InMemoryChangeLog(),
        loyalty = loyalty ?? InMemoryLoyaltyRepository(),
        org = org ?? InMemoryOrgRepository(),
        appLock = appLock ?? AppLock(auth: _NoDeviceAuth(), storage: MemoryLockFlagStorage()),
        settings = settings ?? InMemoryWorkspaceSettings(),
        api = api ?? auth?.api ?? ApiClient.unconfigured(),
        auth = auth ??
            AuthService(api: api ?? ApiClient.unconfigured(), storage: MemorySessionStorage()),
        _locale = ValueNotifier(locale);

  /// Business data store; production startup requires durable SQLite.
  final LocalStore store;

  final BusinessRepository repository;

  /// Records for institution workspaces (people, groups, attendance,
  /// charges, collections, appointments). Shares the SQLite database in
  /// production; tests default to memory.
  final InstitutionRepository institution;

  /// Notices, class routine, exams and marks, issued certificates.
  final AcademicRepository academic;

  /// Product stock for shops.
  final InventoryRepository inventory;

  /// Staff and attendance, shared by every kind of workspace.
  final StaffRepository staff;
  final CashCloseRepository cashCloses;

  /// Named settings kept with the business data (and in its backup).
  final KeyValueSettings keyValues;

  /// Customer points.
  final LoyaltyRepository loyalty;

  /// Nonprofit and association records.
  final OrgRepository org;

  Future<LoyaltyRule> loyaltyRule() async => LoyaltyRule.decode(await keyValues.read(LoyaltyRule.storageKey));
  Future<void> saveLoyaltyRule(LoyaltyRule rule) => keyValues.write(LoyaltyRule.storageKey, rule.encode());

  /// Every change to records, newest first.
  final ChangeLog changeLog;
  late final ChangeRecorder changes = ChangeRecorder(changeLog);

  /// Locks the app behind the phone's own screen lock.
  final AppLock appLock;

  /// The institution's own look for printed pages.
  late final DocumentStyleStore documentStyles = DocumentStyleStore(keyValues.read, keyValues.write);

  /// Closes the organization's database before another one opens.
  Future<void> close() async {
    final s = store;
    if (s is SqliteStore) await s.database.close();
  }

  /// Who is using the phone: the owner or a staff member.
  late final StaffSession session = StaffSession(read: keyValues.read, write: keyValues.write);

  Future<ClassSetupBook> classSetup() async => ClassSetupBook.decode(await keyValues.read(ClassSetupBook.storageKey));
  Future<void> saveClassSetup(ClassSetupBook book) => keyValues.write(ClassSetupBook.storageKey, book.encode());

  /// Courses taught on this phone and each learner's progress.
  Future<CourseBook> courses() async => CourseBook.decode(await keyValues.read(CourseBook.storageKey));
  Future<void> saveCourses(CourseBook book) => keyValues.write(CourseBook.storageKey, book.encode());

  /// The personal money book (accounts, income and spending, budgets, debts).
  Future<DoctorBook> doctors() async => DoctorBook.decode(await keyValues.read(DoctorBook.storageKey));
  Future<void> saveDoctors(DoctorBook book) => keyValues.write(DoctorBook.storageKey, book.encode());

  Future<GradingScale> gradingScale() async => GradingScale.decode(await keyValues.read(GradingScale.storageKey));
  Future<void> saveGradingScale(GradingScale scale) => keyValues.write(GradingScale.storageKey, scale.encode());

  Future<DiscountBook> discounts() async => DiscountBook.decode(await keyValues.read(DiscountBook.storageKey));
  Future<void> saveDiscounts(DiscountBook book) => keyValues.write(DiscountBook.storageKey, book.encode());

  Future<PersonalBook> personalBook() async => PersonalBook.decode(await keyValues.read(PersonalBook.storageKey));
  Future<void> savePersonalBook(PersonalBook book) => keyValues.write(PersonalBook.storageKey, book.encode());

  /// Days with no classes or the organization closed.
  Future<HolidayBook> holidays() async => HolidayBook.decode(await keyValues.read(HolidayBook.storageKey));
  Future<void> saveHolidays(HolidayBook book) => keyValues.write(HolidayBook.storageKey, book.encode());

  /// Heads money is taken or charged under, in the organization's words.
  Future<List<String>> feeHeads(PersonKind kind, AppLocale locale) async =>
      FeeHeads.decode(await keyValues.read(FeeHeads.storageKey)) ??
      [for (final k in defaultFeeHeadKeys[kind]!) AppText.get(locale, k)];

  /// Fixed amounts for some heads, by head name.
  Future<Map<String, int>> feePrices() async => FeeHeads.decodePrices(await keyValues.read(FeeHeads.pricesKey));
  Future<void> saveFeePrices(Map<String, int> prices) => keyValues.write(FeeHeads.pricesKey, FeeHeads.encodePrices(prices));

  /// Saves the organization's heads; null goes back to the standard list.
  Future<void> saveFeeHeads(List<String>? heads) =>
      keyValues.write(FeeHeads.storageKey, heads == null ? '' : FeeHeads.encode(heads));

  /// More details for a person, such as parents, birth date and blood group.
  Future<Map<String, String>> personExtra(String personId) async => PersonExtra.decode(await keyValues.read(PersonExtra.key(personId)));
  Future<void> savePersonExtra(String personId, Map<String, String> values) =>
      keyValues.write(PersonExtra.key(personId), PersonExtra.encode(values));

  /// A person's photo for ID cards, kept small on the phone.
  Future<Uint8List?> personPhoto(String personId) async {
    final raw = await keyValues.read('person_photo_$personId');
    if (raw == null || raw.isEmpty) return null;
    try {
      return base64Decode(raw);
    } on FormatException {
      return null;
    }
  }

  Future<void> savePersonPhoto(String personId, Uint8List? png) =>
      keyValues.write('person_photo_$personId', png == null ? '' : base64Encode(png));

  /// Hospital beds, stays and ambulance trips.
  Future<WardBook> ward() async => WardBook.decode(await keyValues.read(WardBook.storageKey));
  Future<void> saveWard(WardBook book) => keyValues.write(WardBook.storageKey, book.encode());

  /// The organization's own page, kept on the phone.
  late final OwnPageStore ownPage = OwnPageStore(read: keyValues.read, write: keyValues.write);

  /// Staff pay, recorded as salary expenses in the shared ledger.
  late final StaffService staffService = StaffService(staff: staff, business: repository);
  late final CashCloseService cashClose = CashCloseService(closes: cashCloses, business: repository);

  /// Device settings such as the modules picked for an "other" dashboard.
  final WorkspaceSettings settings;

  final ClinicalRepository? _clinical;

  /// Medicine store, stock and prescriptions. The in-memory default bills
  /// into [institution] so dispensing shows on the patient's account.
  late final ClinicalRepository clinical = _clinical ?? InMemoryClinicalRepository(institution: institution);

  /// Shared income, expense and profit reports for every kind of workspace.
  late final AccountsService accounts = AccountsService(business: repository, institution: institution, org: org);

  /// Platform backend client. Unconfigured builds report that online
  /// features are unavailable instead of failing silently.
  final ApiClient api;

  /// Optional online account (phone + one-time code). Local workspaces never
  /// depend on it.
  final AuthService auth;
  final OnboardingService onboarding;
  final DiagnosticCollector diagnostics;

  /// Export service. Diagnostic exports use [diagnosticsReportSource].
  final DefaultExportService exportService;
  final DiagnosticReportSource diagnosticsReportSource;
  final ShareService shareService;

  /// Resolves the export file adapter. In production this writes into the
  /// user-visible exports directory (app-specific external storage on
  /// Android, falling back to the app documents directory); tests inject a
  /// fake adapter without real I/O.
  final Future<ExportFileAdapter> Function() exportFileAdapter;

  /// Human-readable version/build label, e.g. `0.1.0 (1)`.
  final String appVersionLabel;

  final ValueNotifier<AppLocale> _locale;
  AppLocale get currentLocale => _locale.value;
  ValueListenable<AppLocale> get localeChanges => _locale;

  void setLocale(AppLocale locale) => _locale.value = locale;

  final ValueNotifier<ThemeMode> _themeMode = ValueNotifier(ThemeMode.system);
  ValueListenable<ThemeMode> get themeChanges => _themeMode;

  final ValueNotifier<ThemeDesign> _themeDesign = ValueNotifier(const ThemeDesign());
  ValueListenable<ThemeDesign> get themeDesign => _themeDesign;
  void setThemeDesign(ThemeDesign design) => _themeDesign.value = design;

  /// Bumped after a backup is restored, so the app reloads everything from
  /// the replaced records.
  final ValueNotifier<int> dataReloads = ValueNotifier(0);
  void setThemeMode(ThemeMode mode) => _themeMode.value = mode;

  static Future<AppServices> create({
    AppLocale locale = AppLocale.bangla,
    Future<LocalStore> Function()? openStore,
  }) async {
    // Persistent diagnostic log, wired before any work that may fail so the
    // failure itself is recorded and survives a crash.
    late PersistentDiagnosticLog diagnosticLog;
    var diagnosticLogReady = false;
    final eventStore = DiagnosticStore();
    final collector = DiagnosticCollector(
      store: eventStore,
      persist: (event) {
        if (!diagnosticLogReady) return Future<void>.value();
        return diagnosticLog.append(event);
      },
    );

    try {
      final docsDir = await getApplicationDocumentsDirectory();
      diagnosticLog = PersistentDiagnosticLog(
        File(p.join(docsDir.path, 'diagnostics.jsonl')),
      );
      await diagnosticLog.load();
      for (final event in diagnosticLog.events) {
        eventStore.add(event);
      }
      diagnosticLogReady = true;
    } catch (error, stack) {
      collector.record(
        level: 'warning',
        category: 'lifecycle',
        operation: 'diagnostic_log_init',
        message: 'persistent diagnostic log unavailable; in-memory only',
        error: error.toString(),
        stackTrace: stack.toString(),
      );
    }

    LocalStore dataStore;
    try {
      dataStore = await (openStore?.call() ?? SqliteStore.open());
      collector.record(
        level: 'info',
        category: 'database',
        operation: 'database_open',
        message: 'SQLite database opened',
      );
    } catch (_) {
      collector.record(
        level: 'error',
        category: 'database',
        operation: 'database_open',
        message: 'SQLite open failed; business data unavailable',
      );
      // Never present volatile memory as a successful durable workspace.
      // The original database is left untouched for retry/recovery.
      throw const StorageUnavailableException();
    }

    collector.record(
      level: 'info',
      category: 'lifecycle',
      operation: 'app_start',
      message: 'application started',
    );

    final repository = DefaultBusinessRepository(dataStore);
    final onboarding = OnboardingService(repository);

    var appVersionLabel = kFallbackPackageInfo;
    var platform = 'unknown';
    var deviceModel = 'unknown';
    var osVersion = 'unknown';
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      appVersionLabel = formatPackageInfo(packageInfo);
      collector.record(
        level: 'info',
        category: 'lifecycle',
        operation: 'package_info',
        message: 'package info captured',
        details: {
          'version': packageInfo.version,
          'build_number': packageInfo.buildNumber,
        },
      );
    } catch (error) {
      collector.record(
        level: 'warning',
        category: 'lifecycle',
        operation: 'package_info',
        message: 'package info unavailable',
        error: error.toString(),
      );
    }

    try {
      if (Platform.isAndroid) {
        platform = 'android';
        final android = await DeviceInfoPlugin().androidInfo;
        deviceModel =
            '${android.brand} ${android.model} (${android.device})'.trim();
        osVersion = '${android.version.release} (SDK ${android.version.sdkInt})';
      } else {
        platform = Platform.operatingSystem;
      }
    } catch (error) {
      collector.record(
        level: 'warning',
        category: 'lifecycle',
        operation: 'device_info',
        message: 'device info unavailable',
        error: error.toString(),
      );
    }

    final api = ApiClient.fromEnvironment();
    final auth = AuthService(
      api: api,
      storage: PreferencesSessionStorage(),
      google: GoogleSignInIdentity.fromEnvironment(),
    );
    await auth.restore();

    final reportSource = AppDiagnosticReportSource(
      collector: collector,
      appVersion: _versionPart(appVersionLabel),
      buildNumber: _buildNumberPart(appVersionLabel),
      platform: platform,
      deviceModel: deviceModel,
      osVersion: osVersion,
      locale: locale == AppLocale.bangla ? 'bn' : 'en',
      runtimeMode: _runtimeMode(),
    );

    final keyValues = dataStore is SqliteStore ? SqliteKeyValueSettings(dataStore.database) : null;
    return AppServices(
      store: dataStore,
      repository: repository,
      onboarding: onboarding,
      diagnostics: collector,
      exportService: DefaultExportService(
        store: dataStore,
        reportSource: reportSource,
      ),
      diagnosticsReportSource: reportSource,
      shareService: const AndroidShareService(),
      exportFileAdapter: () async =>
          LocalExportFileAdapter(directory: await _defaultExportsDirectory()),
      appVersionLabel: appVersionLabel,
      locale: locale,
      institution: dataStore is SqliteStore
          ? SqliteInstitutionRepository(dataStore.database)
          : InMemoryInstitutionRepository(),
      academic: dataStore is SqliteStore
          ? SqliteAcademicRepository(dataStore.database)
          : InMemoryAcademicRepository(),
      clinical: dataStore is SqliteStore ? SqliteClinicalRepository(dataStore.database) : null,
      inventory: dataStore is SqliteStore ? SqliteInventoryRepository(dataStore.database) : null,
      staff: dataStore is SqliteStore ? SqliteStaffRepository(dataStore.database) : null,
      cashCloses: dataStore is SqliteStore ? SqliteCashCloseRepository(dataStore.database) : null,
      keyValues: keyValues,
      changeLog: dataStore is SqliteStore ? SqliteChangeLog(dataStore.database) : null,
      loyalty: dataStore is SqliteStore ? SqliteLoyaltyRepository(dataStore.database) : null,
      org: dataStore is SqliteStore ? SqliteOrgRepository(dataStore.database) : null,
      appLock: AppLock(auth: LocalDeviceAuth(), storage: PreferencesLockFlagStorage()),
      settings: keyValues == null
          ? PreferencesWorkspaceSettings()
          : KeyValueWorkspaceSettings(read: keyValues.read, write: keyValues.write),
      api: api,
      auth: auth,
    );
  }

  static Future<Directory> _defaultExportsDirectory() async {
    Directory? base;
    try {
      base = await getExternalStorageDirectory();
    } catch (_) {
      base = null;
    }
    base ??= await getApplicationDocumentsDirectory();
    final exports = Directory(p.join(base.path, 'exports'));
    await exports.create(recursive: true);
    return exports;
  }

  static String _versionPart(String label) {
    final close = label.lastIndexOf(' (');
    return close > 0 ? label.substring(0, close) : label;
  }

  static String _buildNumberPart(String label) {
    final open = label.indexOf(' (');
    final close = label.lastIndexOf(')');
    if (open > 0 && close > open) {
      return label.substring(open + 2, close);
    }
    return '0';
  }

  static String _runtimeMode() {
    if (kDebugMode) return 'debug';
    if (kProfileMode) return 'profile';
    return 'release';
  }
}

/// Used when no phone lock is wired in (tests and the default): never
/// available, so the lock can't be turned on.
class _NoDeviceAuth implements DeviceAuth {
  @override
  Future<bool> available() async => false;

  @override
  Future<bool> confirm(String reason) async => false;
}
