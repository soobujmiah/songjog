/// A link that opens Google Calendar's "new event" page filled in, so the
/// owner can save it to their own calendar with one tap. Nothing is sent
/// anywhere until they press Save in Google Calendar; no sign-in or server
/// is needed here.
Uri googleCalendarLink({
  required String title,
  required DateTime start,
  DateTime? end,
  bool allDay = false,
  String? details,
  String? location,
}) {
  String two(int v) => v.toString().padLeft(2, '0');
  String day(DateTime d) => '${d.year}${two(d.month)}${two(d.day)}';
  String stamp(DateTime d) => '${day(d)}T${two(d.hour)}${two(d.minute)}00';
  final dates = allDay
      ? '${day(start)}/${day(DateTime(start.year, start.month, start.day + 1))}'
      : '${stamp(start)}/${stamp(end ?? start.add(const Duration(minutes: 30)))}';
  return Uri.https('calendar.google.com', '/calendar/render', {
    'action': 'TEMPLATE',
    'text': title,
    'dates': dates,
    'ctz': 'Asia/Dhaka',
    if (details != null && details.trim().isNotEmpty) 'details': details.trim(),
    if (location != null && location.trim().isNotEmpty) 'location': location.trim(),
  });
}
