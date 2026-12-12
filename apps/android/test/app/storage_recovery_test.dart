import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/main.dart';
import 'package:songjog/presentation/welcome/welcome_page.dart';

class _NoopShare implements ShareService {
  @override
  Future<bool> shareFile({
    required String path,
    required String mimeType,
    String? title,
  }) async => false;
}

class _NoopExport implements ExportFileAdapter {
  @override
  Future<String> save(ExportPayload payload) async => '';

  @override
  Future<void> share(ExportPayload payload) async {}
}

class _ReportSource implements DiagnosticReportSource {
  @override
  DiagnosticReport build() => const DiagnosticReport(
    appVersion: 'test',
    buildNumber: '1',
    platform: 'test',
    deviceModel: 'test',
    events: [],
  );
}

class _FailOnceStore extends InMemoryStore {
  int reads = 0;

  @override
  Future<BusinessProfile?> loadBusinessProfile() async {
    reads++;
    if (reads == 1) throw StateError('private storage error');
    return super.loadBusinessProfile();
  }
}

AppServices _services(LocalStore store) {
  final repository = DefaultBusinessRepository(store);
  return AppServices(
    store: store,
    repository: repository,
    onboarding: OnboardingService(repository),
    diagnostics: DiagnosticCollector(),
    exportService: DefaultExportService(store: store),
    diagnosticsReportSource: _ReportSource(),
    shareService: _NoopShare(),
    exportFileAdapter: () async => _NoopExport(),
    appVersionLabel: 'test',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('storage open failure fails closed without volatile fallback', () async {
    final directory = await Directory.systemTemp.createTemp('songjog-recovery-');
    try {
      final existing = File('${directory.path}/existing-data');
      await existing.writeAsString('existing data');
      await expectLater(
        AppServices.create(
          openStore: () async => throw StateError('private storage error'),
        ),
        throwsA(isA<StorageUnavailableException>()),
      );
      expect(await existing.readAsString(), 'existing data');
    } finally {
      await directory.delete(recursive: true);
    }
  });

  for (final locale in AppLocale.values) {
    testWidgets('startup error and retry are safe in ${locale.name}', (tester) async {
      var attempts = 0;
      final services = _services(InMemoryStore());
      await tester.pumpWidget(
        SongjogBootstrap(
          locale: locale,
          createServices: () async {
            attempts++;
            if (attempts == 1) throw const StorageUnavailableException();
            return services;
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppText.get(locale, 'storage_unavailable_title')), findsOneWidget);
      expect(find.textContaining('private storage error'), findsNothing);
      expect(find.byType(WelcomePage), findsNothing);
      await tester.tap(find.text(AppText.get(locale, 'retry')));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.byType(WelcomePage), findsOneWidget);
    });
  }

  for (final locale in AppLocale.values) {
    testWidgets('non-storage startup failure is not mislabeled in ${locale.name}', (tester) async {
      await tester.pumpWidget(
        SongjogBootstrap(
          locale: locale,
          createServices: () async => throw StateError('private startup error'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppText.get(locale, 'startup_unavailable_title')), findsOneWidget);
      expect(find.text(AppText.get(locale, 'storage_unavailable_title')), findsNothing);
      expect(find.textContaining('private startup error'), findsNothing);
      expect(find.byType(WelcomePage), findsNothing);
    });
  }

  testWidgets('profile read failure does not open onboarding and can retry', (tester) async {
    final store = _FailOnceStore();
    await tester.pumpWidget(
      SongjogApp(services: _services(store), locale: AppLocale.english),
    );
    await tester.pumpAndSettle();
    expect(find.byType(WelcomePage), findsNothing);
    expect(find.text(AppText.get(AppLocale.english, 'storage_unavailable_title')), findsOneWidget);
    expect(find.textContaining('private storage error'), findsNothing);

    await tester.tap(find.text(AppText.get(AppLocale.english, 'retry')));
    await tester.pumpAndSettle();
    expect(store.reads, 2);
    expect(find.byType(WelcomePage), findsOneWidget);
  });
}
