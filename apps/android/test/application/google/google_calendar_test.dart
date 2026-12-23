import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/application/google/google_calendar.dart';

void main() {
  test('a timed appointment fills Google Calendar with Dhaka time and a half-hour slot', () {
    final uri = googleCalendarLink(
      title: 'সাক্ষাৎ: রিমা',
      start: DateTime(2026, 12, 24, 9, 5),
      details: 'আলো ক্লিনিক',
      location: 'মিরপুর',
    );
    expect(uri.host, 'calendar.google.com');
    expect(uri.path, '/calendar/render');
    expect(uri.queryParameters['action'], 'TEMPLATE');
    expect(uri.queryParameters['text'], 'সাক্ষাৎ: রিমা');
    expect(uri.queryParameters['dates'], '20261224T090500/20261224T093500');
    expect(uri.queryParameters['ctz'], 'Asia/Dhaka');
    expect(uri.queryParameters['location'], 'মিরপুর');
  });

  test('a day-long meeting runs to the next day, across a month end', () {
    final uri = googleCalendarLink(title: 'সভা', start: DateTime(2026, 12, 31), allDay: true, details: ' ');
    expect(uri.queryParameters['dates'], '20261231/20270101');
    expect(uri.queryParameters.containsKey('details'), isFalse);
  });
}
