import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/l10n/app_text.dart';
import 'package:songjog/presentation/lms/lesson_media.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: Center(child: child)));

void main() {
  tearDown(LessonMedia.resetForTests);

  group('youtubeVideoId', () {
    test('reads watch, short, embed, live and youtu.be links', () {
      const id = 'dQw4w9WgXcQ';
      for (final url in [
        'https://www.youtube.com/watch?v=$id',
        'https://m.youtube.com/watch?v=$id&t=42s',
        'https://youtube.com/shorts/$id',
        'https://www.youtube.com/embed/$id',
        'https://www.youtube.com/live/$id?feature=share',
        'https://www.youtube-nocookie.com/embed/$id',
        'https://youtu.be/$id?si=abc',
        '  https://youtu.be/$id  ',
      ]) {
        expect(youtubeVideoId(url), id, reason: url);
      }
    });

    test('ignores other hosts, plain http and malformed ids', () {
      for (final url in [
        'https://drive.google.com/file/d/abc/view',
        'http://www.youtube.com/watch?v=dQw4w9WgXcQ',
        'https://www.youtube.com/watch?v=short',
        'https://evil.example/watch?v=dQw4w9WgXcQ',
        'https://youtube.com.evil.example/watch?v=dQw4w9WgXcQ',
        'https://www.youtube.com/channel/UC1234567890',
        'not a url',
      ]) {
        expect(youtubeVideoId(url), isNull, reason: url);
      }
    });
  });

  testWidgets('a YouTube lesson plays inside the app', (tester) async {
    String? embedded;
    LessonMedia.embedBuilder = (id, locale) {
      embedded = id;
      return const SizedBox(key: Key('embed'), width: 160, height: 90);
    };
    await tester.pumpWidget(_host(const LessonVideo(
      url: 'https://youtu.be/dQw4w9WgXcQ',
      locale: AppLocale.bangla,
    )));
    expect(embedded, 'dQw4w9WgXcQ');
    expect(find.byKey(const Key('embed')), findsOneWidget);
    expect(find.text(AppText.get(AppLocale.bangla, 'open_video')), findsNothing);
  });

  testWidgets('a Drive video opens outside the app, and failures are told', (tester) async {
    final opened = <Uri>[];
    var result = true;
    LessonMedia.openLink = (uri) async {
      opened.add(uri);
      return result;
    };
    await tester.pumpWidget(_host(const LessonVideo(
      url: 'https://drive.google.com/file/d/abc/view',
      locale: AppLocale.bangla,
    )));
    await tester.tap(find.text(AppText.get(AppLocale.bangla, 'open_video')));
    await tester.pump();
    expect(opened.single.host, 'drive.google.com');
    expect(find.text(AppText.get(AppLocale.bangla, 'link_open_failed')), findsNothing);

    result = false;
    await tester.tap(find.text(AppText.get(AppLocale.bangla, 'open_video')));
    await tester.pump();
    expect(find.text(AppText.get(AppLocale.bangla, 'link_open_failed')), findsOneWidget);
  });

  testWidgets('a lesson file card opens its link', (tester) async {
    final opened = <Uri>[];
    LessonMedia.openLink = (uri) async {
      opened.add(uri);
      return true;
    };
    await tester.pumpWidget(_host(const LessonLinkCard(
      url: 'https://drive.google.com/file/d/notes/view',
      locale: AppLocale.english,
      icon: Icons.description_outlined,
      titleKey: 'lesson_file',
      actionKey: 'open_file',
    )));
    expect(find.text('Lesson file'), findsOneWidget);
    await tester.tap(find.text('Open file'));
    await tester.pump();
    expect(opened.single.path, '/file/d/notes/view');
  });
}
