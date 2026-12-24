import 'dart:convert';
import 'dart:typed_data';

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
import 'package:songjog/presentation/common/document_output.dart';

class _FakeExportAdapter implements ExportFileAdapter {
  @override
  Future<String> save(ExportPayload payload) async => 'memory:/unused';

  @override
  Future<void> share(ExportPayload payload) async {}
}

class _RecordingShare implements ShareService {
  final shared = <(String, String)>[];

  @override
  Future<bool> shareFile({required String path, required String mimeType, String? title}) async {
    shared.add((path, mimeType));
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

// A 1x1 white PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==',
);

void main() {
  tearDown(DocumentOutput.resetForTests);

  test('a page picture becomes a one-page PDF of the right size', () async {
    final bytes = await pdfFromImage(_png, pageWidthPt: 595, pageHeightPt: 842);
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    expect(latin1.decode(bytes), contains('/MediaBox'));
  });

  testWidgets('the preview shares the page as a PDF and as a picture', (tester) async {
    final saved = <String, Uint8List>{};
    DocumentOutput.save = (name, bytes) async {
      saved[name] = bytes;
      return '/tmp/$name';
    };
    final store = InMemoryStore();
    final repository = DefaultBusinessRepository(store);
    final share = _RecordingShare();
    final services = AppServices(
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
    await tester.pumpWidget(MaterialApp(
      home: DocumentPreviewScreen(
        services: services,
        locale: AppLocale.bangla,
        title: 'প্রত্যয়নপত্র',
        filename: 'certificate_2026-0001',
        page: const Center(child: Text('রিমা আক্তার')),
      ),
    ));
    expect(find.text('রিমা আক্তার'), findsOneWidget);

    Future<void> tapAndWait(Key key) async {
      await tester.tap(find.byKey(key));
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
      await tester.pump();
    }

    await tapAndWait(const Key('document_share_pdf'));
    await tapAndWait(const Key('document_share_image'));
    expect(saved.keys, containsAll(['certificate_2026-0001.pdf', 'certificate_2026-0001.png']));
    expect(ascii.decode(saved['certificate_2026-0001.pdf']!.sublist(0, 5)), '%PDF-');
    expect(share.shared.map((s) => s.$2), ['application/pdf', 'image/png']);
  });
}
