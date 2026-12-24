import 'dart:convert';

/// Days with no classes (or the organization closed), from a notice or set
/// by hand. [to] is the last day off, inclusive.
class Holiday {
  const Holiday({required this.id, required this.title, required this.from, required this.to, this.noticeId});

  final String id;
  final String title;
  final DateTime from;
  final DateTime to;
  final String? noticeId;

  bool covers(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return !d.isBefore(DateTime(from.year, from.month, from.day)) && !d.isAfter(DateTime(to.year, to.month, to.day));
  }

  Map<String, Object?> toJson() =>
      {'id': id, 'title': title, 'from': from.toIso8601String(), 'to': to.toIso8601String(), 'notice': noticeId};

  static Holiday? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String || raw['title'] is! String) return null;
    final from = DateTime.tryParse('${raw['from']}');
    final to = DateTime.tryParse('${raw['to']}');
    if (from == null || to == null || to.isBefore(from)) return null;
    return Holiday(id: raw['id'] as String, title: raw['title'] as String, from: from, to: to, noticeId: raw['notice'] is String ? raw['notice'] as String : null);
  }
}

class HolidayBook {
  const HolidayBook([this.items = const []]);

  static const storageKey = 'holidays';

  final List<Holiday> items;

  List<Holiday> on(DateTime day) => items.where((h) => h.covers(day)).toList();

  Holiday? forNotice(String noticeId) => items.where((h) => h.noticeId == noticeId).firstOrNull;

  HolidayBook withHoliday(Holiday h) => HolidayBook([...items.where((x) => x.id != h.id), h]);

  HolidayBook without(String id) => HolidayBook(items.where((x) => x.id != id).toList());

  HolidayBook withoutNotice(String noticeId) => HolidayBook(items.where((x) => x.noticeId != noticeId).toList());

  String encode() => jsonEncode([for (final h in items) h.toJson()]);

  static HolidayBook decode(String? raw) {
    if (raw == null || raw.isEmpty) return const HolidayBook();
    try {
      final list = jsonDecode(raw);
      return HolidayBook([if (list is List) for (final h in list) ?Holiday.fromJson(h)]);
    } on FormatException {
      return const HolidayBook();
    }
  }
}
