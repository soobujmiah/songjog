import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/welcome/intro_tour_screen.dart';

void main() {
  const locale = AppLocale.bangla;
  String t(String key) => AppText.get(locale, key);

  testWidgets('the tour walks four pages and ends by starting setup', (tester) async {
    bool? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await Navigator.of(context).push<bool>(
              MaterialPageRoute<bool>(builder: (_) => const IntroTourScreen(locale: locale)),
            );
          },
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(t('tour_1_title')), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const Key('tour_next')));
      await tester.pumpAndSettle();
    }
    expect(find.text(t('tour_4_title')), findsOneWidget);
    expect(find.text(t('create_account')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tour_next')));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });
}
