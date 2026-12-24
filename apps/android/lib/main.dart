import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'app/app_services.dart';
import 'app/app_theme.dart';
import 'app/workspace_directory.dart';
import 'data/local/sqlite_store.dart';
import 'app/theme_backdrop.dart';
import 'app/theme_design.dart';
import 'app/theme_preference.dart';
import 'domain/models/business_profile.dart';
import 'l10n/app_text.dart';
import 'l10n/term_overrides.dart';
import 'presentation/security/lock_screen.dart';
import 'presentation/welcome/brand_splash.dart';
import 'presentation/welcome/welcome_page.dart';
import 'presentation/workspace/workspace_picker_screen.dart';
import 'presentation/workspace/workspace_shell.dart';

const _localeKey = 'songjog_locale';

/// Global locale accessor so any screen can read the current locale without
/// threading it through every widget constructor or navigating back to the root.
AppLocale _currentLocale = AppLocale.bangla;
AppLocale get globalLocale => _currentLocale;

Future<void> setLocale(AppLocale locale) async {
  _currentLocale = locale;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_localeKey, locale == AppLocale.bangla ? 'bangla' : 'english');
}

Future<AppLocale> loadSavedLocale() async {
  final prefs = await SharedPreferences.getInstance();
  final savedLocale = prefs.getString(_localeKey);
  _currentLocale = savedLocale == 'english' ? AppLocale.english : AppLocale.bangla;
  return _currentLocale;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final initialLocale = await loadSavedLocale();
  final initialTheme = await ThemePreference.load();
  final initialDesign = await ThemeDesignStore.load();

  runApp(
    SongjogBootstrap(
      locale: initialLocale,
      splash: const Duration(milliseconds: 1600),
      createServices: () async {
        final directory = await WorkspaceDirectory.load();
        final entry = directory.active;
        if (entry == null) throw const NoActiveWorkspace();
        final services = await AppServices.create(
          locale: initialLocale,
          openStore: () async => SqliteStore.open(databasePath: p.join(await getDatabasesPath(), entry.dbFile)),
        );
        // Keep the list of organizations named as the owner names them.
        final profile = await services.repository.getProfile();
        if (profile != null) {
          directory.describe(entry.id, name: profile.name, type: profile.businessType.name);
          await directory.save();
        }
        services.setThemeMode(initialTheme);
        services.setThemeDesign(initialDesign);
        await TermOverrides.apply(services.keyValues);
        await services.appLock.load();
        await services.session.load();
        _installGlobalErrorHandlers(services);
        return services;
      },
    ),
  );
}

/// Routes uncaught framework and platform errors into the diagnostic
/// collector so they appear in the diagnostic export without masking the
/// default handling.
void _installGlobalErrorHandlers(AppServices services) {
  final diagnostics = services.diagnostics;

  FlutterError.onError = (details) {
    diagnostics.record(
      level: 'error',
      category: 'render',
      operation: 'flutter_error',
      message: details.exceptionAsString(),
      error: details.exceptionAsString(),
      stackTrace: details.stack?.toString(),
    );
    FlutterError.presentError(details);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    diagnostics.record(
      level: 'error',
      category: 'other',
      operation: 'unhandled_exception',
      message: error.toString(),
      stackTrace: stack.toString(),
    );
    return true;
  };
}

/// Opens services before showing a workspace. Failed storage never falls back
/// to an editable, volatile workspace; retry leaves the original data in place.
class SongjogBootstrap extends StatefulWidget {
  const SongjogBootstrap({
    super.key,
    required this.locale,
    required this.createServices,
    this.splash = Duration.zero,
  });

  final AppLocale locale;
  final Future<AppServices> Function() createServices;

  /// How long the opening screen with the logo and name stays at the least.
  final Duration splash;

  @override
  State<SongjogBootstrap> createState() => _SongjogBootstrapState();
}

class _SongjogBootstrapState extends State<SongjogBootstrap> {
  late Future<AppServices> _services;
  late bool _splashing = widget.splash > Duration.zero;

  @override
  void initState() {
    super.initState();
    _services = widget.createServices();
    if (_splashing) {
      Future<void>.delayed(widget.splash, () {
        if (mounted) setState(() => _splashing = false);
      });
    }
    AppRestart.requests.addListener(_restart);
  }

  @override
  void dispose() {
    AppRestart.requests.removeListener(_restart);
    super.dispose();
  }

  /// Closes the open organization and starts again from the directory.
  Future<void> _restart() async {
    final old = _services;
    setState(() {
      _services = () async {
        try {
          await (await old).close();
        } catch (_) {
          // An organization that failed to open has nothing to close.
        }
        return widget.createServices();
      }();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppServices>(
      future: _services,
      builder: (context, snapshot) {
        if (_splashing || snapshot.connectionState != ConnectionState.done) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            home: BrandSplash(locale: widget.locale),
          );
        }
        if (snapshot.error is NoActiveWorkspace) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            home: WorkspacePickerScreen(locale: widget.locale),
          );
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return MaterialApp(
            home: StorageUnavailableScreen(
              locale: widget.locale,
              storageFailure: snapshot.error is StorageUnavailableException,
              onRetry: () {
                setState(() {
                  _services = widget.createServices();
                });
              },
            ),
          );
        }
        return SongjogApp(services: snapshot.requireData, locale: widget.locale);
      },
    );
  }
}

class StorageUnavailableScreen extends StatelessWidget {
  const StorageUnavailableScreen({
    super.key,
    required this.locale,
    required this.onRetry,
    this.storageFailure = true,
  });

  final AppLocale locale;
  final VoidCallback onRetry;
  final bool storageFailure;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppText.get(locale, storageFailure ? 'storage_unavailable_title' : 'startup_unavailable_title'),
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Text(
                  AppText.get(locale, storageFailure ? 'storage_unavailable_message' : 'startup_unavailable_message'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: onRetry,
                  child: Text(AppText.get(locale, 'retry')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SongjogApp extends StatefulWidget {
  const SongjogApp({super.key, required this.services, this.locale = AppLocale.bangla});

  final AppServices services;
  final AppLocale locale;

  @override
  State<SongjogApp> createState() => _SongjogAppState();
}

class _SongjogAppState extends State<SongjogApp> with WidgetsBindingObserver {
  late Future<BusinessProfile?> _profile =
      widget.services.repository.getProfile();
  late AppLocale _locale = widget.locale;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    widget.services.setLocale(_locale);
    widget.services.dataReloads.addListener(_reload);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.services.dataReloads.removeListener(_reload);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final lock = widget.services.appLock;
    if (state == AppLifecycleState.paused) lock.wentToBackground();
    if (state == AppLifecycleState.resumed) lock.cameBack();
  }

  /// After a restore every screen starts again from the restored records.
  void _reload() {
    if (!mounted) return;
    setState(() {
      _generation++;
      _profile = widget.services.repository.getProfile();
    });
  }

  void _setLocale(AppLocale locale) {
    if (_locale == locale) return;
    setState(() => _locale = locale);
    widget.services.setLocale(locale);
    setLocale(locale);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeDesign>(
      valueListenable: widget.services.themeDesign,
      builder: (context, design, _) => ValueListenableBuilder<ThemeMode>(
      valueListenable: widget.services.themeChanges,
      builder: (context, mode, _) => MaterialApp(
      key: ValueKey(_generation),
      title: AppText.get(_locale, 'app_name'),
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(design),
      darkTheme: AppTheme.dark(design),
      themeMode: mode,
      // While locked, the phone's screen lock stands in front of every screen.
      builder: (context, child) => ThemeBackdrop(design: design, child: ValueListenableBuilder<bool>(
        valueListenable: widget.services.appLock.locked,
        // The screens stay underneath, so unlocking returns to the same place.
        builder: (context, locked, _) => Stack(
          children: [
            ExcludeSemantics(excluding: locked, child: child ?? const SizedBox.shrink()),
            if (locked)
              Positioned.fill(
                child: FutureBuilder<BusinessProfile?>(
                  future: _profile,
                  builder: (context, snapshot) => LockScreen(
                    lock: widget.services.appLock,
                    locale: _locale,
                    title: snapshot.data?.name,
                  ),
                ),
              ),
          ],
        ),
      )),
      home: FutureBuilder<BusinessProfile?>(
        future: _profile,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasError) {
            return StorageUnavailableScreen(
              locale: _locale,
              onRetry: () {
                setState(() {
                  _profile = widget.services.repository.getProfile();
                });
              },
            );
          }
          return snapshot.data == null
              ? WelcomePage(
                  services: widget.services,
                  locale: _locale,
                  onLocaleChanged: _setLocale,
                )
              : WorkspaceShell(
                  services: widget.services,
                  locale: _locale,
                  onLocaleChanged: _setLocale,
                );
        },
      ),
      ),
      ),
    );
  }
}
