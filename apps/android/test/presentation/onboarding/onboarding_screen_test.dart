import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/application/onboarding/onboarding_service.dart';
import 'package:songjog/data/local/in_memory_store.dart';
import 'package:songjog/data/repositories/business_repository.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/presentation/onboarding/onboarding_screen.dart';

void main() {
  late InMemoryStore store;
  late OnboardingService service;

  Finder saveButtonFinder() =>
      find.widgetWithText(FilledButton, AppText.get(AppLocale.bangla, 'continue'));

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingScreen(service: service),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    store = InMemoryStore();
    service = OnboardingService(DefaultBusinessRepository(store));
  });

  testWidgets('save is disabled while the workspace name is empty',
      (tester) async {
    await pumpScreen(tester);
    final button = tester.widget<FilledButton>(saveButtonFinder());
    expect(button.onPressed, isNull);
  });

  testWidgets('save stays disabled for a whitespace-only name', (tester) async {
    await pumpScreen(tester);
    await tester.enterText(find.byType(TextField).first, '   ');
    await tester.pump();
    final button = tester.widget<FilledButton>(saveButtonFinder());
    expect(button.onPressed, isNull);
  });

  testWidgets('save enables when the name is typed and creates the workspace',
      (tester) async {
    await pumpScreen(tester);
    await tester.enterText(find.byType(TextField).first, 'Demo Shop');
    await tester.pump();
    expect(tester.widget<FilledButton>(saveButtonFinder()).onPressed, isNotNull);

    await tester.tap(saveButtonFinder());
    await tester.pumpAndSettle();

    final profile = await store.loadBusinessProfile();
    expect(profile, isNotNull);
    expect(profile!.name, 'Demo Shop');
  });
  for (final locale in AppLocale.values) {
    testWidgets('institution categories follow kind and save in ${locale.name}', (tester) async {
      await tester.pumpWidget(MaterialApp(home: OnboardingScreen(service: service, locale: locale)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Test School');
      await tester.tap(find.byType(DropdownButtonFormField<WorkspaceKind>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppText.get(locale, 'workspace_kind_institution')).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<BusinessType>));
      await tester.pumpAndSettle();
      expect(find.text(AppText.get(locale, 'business_type_school')), findsOneWidget);
      expect(find.text(AppText.get(locale, 'business_type_manufacturing')), findsNothing);
      await tester.tap(find.text(AppText.get(locale, 'business_type_school')).last);
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, AppText.get(locale, 'continue'));
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      final profile = await store.loadBusinessProfile();
      expect(profile?.workspaceKind, WorkspaceKind.institution);
      expect(profile?.businessType, BusinessType.school);
    });
  }

}
