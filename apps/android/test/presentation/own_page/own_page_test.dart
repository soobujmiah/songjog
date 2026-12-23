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
import 'package:songjog/domain/models/own_page.dart';
import 'package:songjog/domain/models/product.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/common/ui_kit.dart';
import 'package:songjog/presentation/own_page/own_page_screen.dart';
import 'package:songjog/presentation/own_page/own_page_view.dart';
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
  name: 'রহিম স্টোর',
  workspaceKind: WorkspaceKind.business,
  businessType: BusinessType.generalShop,
  phone: '01711000000',
  address: 'মিরপুর, ঢাকা',
);

class _NoShare implements ShareService {
  @override
  Future<bool> shareFile({required String path, required String mimeType, String? title}) async => true;
}

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);

  tearDown(LogoFiles.resetForTests);

  test('the page and its photos come back the same; damage falls back to an empty page', () async {
    final values = <String, String>{};
    final store = OwnPageStore(read: (k) async => values[k], write: (k, v) async => values[k] = v);
    expect((await store.load()).isEmpty, isTrue);
    final page = OwnPage(
      tagline: 'সেরা দামে সেরা পণ্য',
      whatsapp: '01711000000',
      items: const [PageItem(id: 'i1', name: 'চাল', priceMinor: 7000, note: '১ কেজি')],
      offers: [PageOffer(id: 'o1', title: 'ঈদ ছাড়', details: '১০% কম', until: DateTime(2026, 12, 31))],
      photoIds: const ['p1'],
    );
    await store.save(page);
    await store.savePhoto('p1', _png);
    final back = await store.load();
    expect(back.tagline, 'সেরা দামে সেরা পণ্য');
    expect(back.items.single.priceMinor, 7000);
    expect(back.offers.single.until, DateTime(2026, 12, 31));
    expect((await store.photos(back))['p1'], _png);
    await store.dropPhoto('p1');
    expect(await store.photo('p1'), isNull);
    values[OwnPage.storageKey] = '{"items":[{"name":1}],"offers":"x"}';
    expect((await store.load()).items, isEmpty);
    values[OwnPage.storageKey] = 'broken';
    expect((await store.load()).isEmpty, isTrue);
    expect(page.offers.single.isOver(DateTime(2027, 1, 1)), isTrue);
    expect(page.offers.single.isOver(DateTime(2026, 12, 31, 20)), isFalse);
  });

  testWidgets('the owner builds the page from the list, adds an offer and a photo, and visitors see it', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final services = _services(_NoShare());
    await services.repository.saveProfile(_profile);
    await services.repository.saveProduct(const Product(id: 'rice', name: 'চাল', sellingPriceMinor: 7000));
    LogoFiles.pick = () async => _png;

    await tester.pumpWidget(MaterialApp(home: OwnPageScreen(services: services, locale: locale)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('own_page_tagline')), 'সেরা দামে সেরা পণ্য');
    await tester.enterText(find.byKey(const Key('own_page_facebook')), 'facebook.com/rahimstore');

    await tester.tap(find.byKey(const Key('own_page_from_catalog')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('own_page_pick_product:rice')));
    await tester.tap(find.byKey(const Key('own_page_pick_done')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('own_page_add_offer')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('own_page_offer_title')), 'শীতের ছাড়');
    await tester.tap(find.byKey(const Key('own_page_offer_done')));
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('own_page_add_photo')));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('own_page_save')));
    await tester.pumpAndSettle();
    expect(find.text(t('own_page_saved')), findsOneWidget);

    final saved = await services.ownPage.load();
    expect(saved.tagline, 'সেরা দামে সেরা পণ্য');
    expect(saved.facebookUrl, 'https://facebook.com/rahimstore');
    expect(saved.items.single.name, 'চাল');
    expect(saved.offers.single.title, 'শীতের ছাড়');
    expect(saved.photoIds, hasLength(1));
    expect(await services.ownPage.photo(saved.photoIds.single), isNotNull);
    expect((await services.changeLog.entries()).first.entity, 'own_page');

    await tester.tap(find.byKey(const Key('own_page_preview')));
    await tester.pumpAndSettle();
    expect(find.text('রহিম স্টোর'), findsOneWidget);
    expect(find.text('শীতের ছাড়'), findsOneWidget);
    expect(find.text(formatMoney(7000, locale)), findsOneWidget);
    expect(find.byKey(const Key('own_page_call')), findsOneWidget);
    expect(find.byKey(const Key('own_page_facebook')), findsOneWidget);
  });

  testWidgets('an offer past its last day is not shown, and the poster has no buttons', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: OwnPageView(
            page: OwnPage(offers: [
              PageOffer(id: 'a', title: 'পুরোনো', until: DateTime(2026, 1, 1)),
              const PageOffer(id: 'b', title: 'চলছে'),
            ]),
            name: 'দোকান',
            accent: Colors.teal,
            locale: locale,
            phone: '01711000000',
            poster: true,
            now: DateTime(2026, 12, 23),
          ),
        ),
      ),
    ));
    expect(find.text('পুরোনো'), findsNothing);
    expect(find.text('চলছে'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.text('01711000000'), findsOneWidget);
  });
}
