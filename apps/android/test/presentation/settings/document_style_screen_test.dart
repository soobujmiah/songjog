import 'dart:convert';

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
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/models/document_style.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/documents/receipt_documents.dart';
import 'package:songjog/presentation/settings/document_style_screen.dart';

class _FakeExportAdapter implements ExportFileAdapter {
  @override
  Future<String> save(ExportPayload payload) async => 'memory:/unused';

  @override
  Future<void> share(ExportPayload payload) async {}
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

// A 1x1 white PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==',
);

AppServices _services(ShareService share) {
  final store = InMemoryStore();
  final repository = DefaultBusinessRepository(store);
  return AppServices(
    store: store,
    repository: repository,
    onboarding: OnboardingService(repository),
    diagnostics: DiagnosticCollector(),
    exportService: DefaultExportService(store: store, reportSource: _FixedReportSource()),
    diagnosticsReportSource: _FixedReportSource(),
    shareService: share,
    exportFileAdapter: () async => _FakeExportAdapter(),
    appVersionLabel: '0.1.0 (1)',
  );
}

const _profile = BusinessProfile(
  id: 'p1',
  name: 'আলোর পাঠশালা',
  workspaceKind: WorkspaceKind.institution,
  businessType: BusinessType.school,
  phone: '01711000000',
  address: 'মিরপুর, ঢাকা',
);

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);

  tearDown(LogoFiles.resetForTests);

  test('a stored style comes back the same, and damage falls back to defaults', () async {
    final values = <String, String>{};
    final store = DocumentStyleStore((k) async => values[k], (k, v) async => values[k] = v);
    expect((await store.load()).template, DocumentTemplate.classic);

    await store.save(DocumentStyle(
      template: DocumentTemplate.modern,
      accent: 0xFF1A4E8A,
      receiptPaper: ReceiptPaper.roll58,
      tagline: 'ইআইআইএন ১২৩৪৫৬',
      footer: 'ধন্যবাদ',
      signatoryName: 'মো. করিম',
      signatoryTitle: 'প্রধান শিক্ষক',
      logoPng: _png,
    ));
    final back = await store.load();
    expect(back.template, DocumentTemplate.modern);
    expect(back.accent, 0xFF1A4E8A);
    expect(back.receiptPaper, ReceiptPaper.roll58);
    expect(back.tagline, 'ইআইআইএন ১২৩৪৫৬');
    expect(back.signatoryTitle, 'প্রধান শিক্ষক');
    expect(back.logoPng, _png);

    values[DocumentStyleStore.key] = '{"template":"nope","accent":"red","logo_png":"%%%"}';
    final damaged = await store.load();
    expect(damaged.template, DocumentTemplate.classic);
    expect(damaged.accent, DocumentStyle.defaultAccent);
    expect(damaged.logoPng, isNull);
    values[DocumentStyleStore.key] = 'not json';
    expect((await store.load()).template, DocumentTemplate.classic);
  });

  testWidgets('the design screen saves the lines, paper and logo, and shows them on a sample receipt', (tester) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final services = _services(_NoShare());
    await services.repository.saveProfile(_profile);
    LogoFiles.pick = () async => _png;

    await tester.pumpWidget(MaterialApp(home: DocumentStyleScreen(services: services, locale: locale)));
    await tester.pumpAndSettle();

    await tester.tap(find.text(t('template_modern')));
    await tester.tap(find.byKey(Key('document_colour_${0xFF8E1B1B.toRadixString(16)}')));
    await tester.enterText(find.byKey(const Key('document_tagline')), 'নিবন্ধন নং ৪৫');
    await tester.enterText(find.byKey(const Key('document_footer')), 'ধন্যবাদ, আবার আসবেন');
    await tester.enterText(find.byKey(const Key('document_signatory_title')), 'অধ্যক্ষ');
    await tester.tap(find.text(t('paper_a4')));
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('document_logo_pick')));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('document_style_save')));
    await tester.pumpAndSettle();

    final saved = await services.documentStyles.load();
    expect(saved.template, DocumentTemplate.modern);
    expect(saved.accent, 0xFF8E1B1B);
    expect(saved.tagline, 'নিবন্ধন নং ৪৫');
    expect(saved.footer, 'ধন্যবাদ, আবার আসবেন');
    expect(saved.signatoryTitle, 'অধ্যক্ষ');
    expect(saved.receiptPaper, ReceiptPaper.a4);
    expect(saved.logoPng, isNotNull);
    expect(find.text(t('document_style_saved')), findsOneWidget);

    await tester.tap(find.byKey(const Key('document_preview_receipt')));
    await tester.pumpAndSettle();
    expect(find.byType(SaleReceiptPage), findsOneWidget);
    expect(find.text('নিবন্ধন নং ৪৫'), findsOneWidget);
    expect(find.text('ধন্যবাদ, আবার আসবেন'), findsOneWidget);
    expect(find.textContaining(t('receipt_in_words')), findsOneWidget);
  });
}

class _NoShare implements ShareService {
  @override
  Future<bool> shareFile({required String path, required String mimeType, String? title}) async => true;
}
