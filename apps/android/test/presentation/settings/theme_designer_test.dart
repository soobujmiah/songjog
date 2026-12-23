import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/app/app_services.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/export/share_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/domain/services/diagnostic_collector.dart';
import 'package:songjog/domain/services/diagnostic_report.dart';
import 'package:songjog/domain/services/export_payload.dart';
import 'package:songjog/domain/services/export_service_impl.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/app/theme_design.dart';
import 'package:songjog/presentation/settings/theme_designer_screen.dart';

class _Report implements DiagnosticReportSource {
  @override
  DiagnosticReport build() => DiagnosticReport(
        appVersion: '0.1.0',
        buildNumber: '1',
        platform: 'android',
        deviceModel: 'test',
        osVersion: '16',
        locale: 'bn',
        runtimeMode: 'test',
        events: const [],
      );
}

class _Exports implements ExportFileAdapter {
  @override
  Future<String> save(ExportPayload payload) async => 'memory:/${payload.filename}';

  @override
  Future<void> share(ExportPayload payload) async {}
}

class _Share implements ShareService {
  @override
  Future<bool> shareFile({required String path, required String mimeType, String? title}) async => true;
}

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);

  testWidgets('a picked colour theme and corner shape are saved for the whole app', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final store = InMemoryStore();
    final repository = DefaultBusinessRepository(store);
    final services = AppServices(
      store: store,
      repository: repository,
      onboarding: OnboardingService(repository),
      diagnostics: DiagnosticCollector(),
      exportService: DefaultExportService(store: store, reportSource: _Report()),
      diagnosticsReportSource: _Report(),
      shareService: _Share(),
      exportFileAdapter: () async => _Exports(),
      appVersionLabel: '0.1.0 (1)',
    );
    ThemeDesign? persisted;
    ThemeDesignerScreen.persist = (d) async => persisted = d;
    addTearDown(() => ThemeDesignerScreen.persist = ThemeDesignStore.save);

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ThemeDesignerScreen(services: services, locale: locale))),
        child: const Text('open'),
      ),
    ))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(t('theme_preview')), findsOneWidget);

    await tester.tap(find.byKey(Key('theme_preset_${0xFF1565C0.toRadixString(16)}')));
    await tester.tap(find.text(t('theme_corners_round')));
    await tester.tap(find.byKey(const Key('theme_borders')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('theme_save')));
    await tester.pumpAndSettle();

    expect(persisted!.seed, 0xFF1565C0);
    expect(services.themeDesign.value.corners, ThemeCorners.round);
    expect(services.themeDesign.value.cardBorders, isFalse);
    expect(find.text(t('theme_saved')), findsOneWidget);
  });
}
