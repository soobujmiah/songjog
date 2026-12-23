import 'dart:convert';

import 'academic_records.dart';

/// A class, section or batch's own setup: seats, class teacher and the
/// subjects taught, with full and pass marks used for its exams.
class GroupSetup {
  const GroupSetup({this.seats, this.teacher, this.room, this.subjects = const [], this.monthlyFeeMinor});

  final int? seats;

  /// The class's monthly tuition, offered when adding a month's fee.
  final int? monthlyFeeMinor;
  final String? teacher;
  final String? room;
  final List<ExamSubject> subjects;

  Map<String, Object?> toJson() => {
        'seats': seats,
        'teacher': teacher,
        'room': room,
        'monthly_fee': monthlyFeeMinor,
        'subjects': [for (final s in subjects) {'name': s.name, 'full': s.fullMarks, 'pass': s.passMarks}],
      };

  static GroupSetup fromJson(Object? raw) {
    if (raw is! Map) return const GroupSetup();
    String? text(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    final list = raw['subjects'];
    return GroupSetup(
      seats: raw['seats'] is int && (raw['seats'] as int) > 0 ? raw['seats'] as int : null,
      teacher: text(raw['teacher']),
      room: text(raw['room']),
      monthlyFeeMinor: raw['monthly_fee'] is int && (raw['monthly_fee'] as int) > 0 ? raw['monthly_fee'] as int : null,
      subjects: [
        if (list is List)
          for (final s in list)
            if (s is Map && s['name'] is String && s['full'] is int && s['pass'] is int &&
                (s['full'] as int) > 0 && (s['pass'] as int) >= 0 && (s['pass'] as int) <= (s['full'] as int))
              ExamSubject(name: s['name'] as String, fullMarks: s['full'] as int, passMarks: s['pass'] as int),
      ],
    );
  }
}

/// Seats and setups for every class and fee-based course.
class ClassSetupBook {
  const ClassSetupBook({this.groups = const {}, this.programSeats = const {}});

  static const storageKey = 'class_setup';

  final Map<String, GroupSetup> groups;
  final Map<String, int> programSeats;

  GroupSetup group(String id) => groups[id] ?? const GroupSetup();

  ClassSetupBook withGroup(String id, GroupSetup setup) =>
      ClassSetupBook(groups: {...groups, id: setup}, programSeats: programSeats);

  ClassSetupBook withProgramSeats(String id, int? seats) => ClassSetupBook(
        groups: groups,
        programSeats: {...programSeats}..remove(id)..addAll({if (seats != null && seats > 0) id: seats}),
      );

  String encode() => jsonEncode({
        'groups': {for (final e in groups.entries) e.key: e.value.toJson()},
        'program_seats': programSeats,
      });

  static ClassSetupBook decode(String? raw) {
    if (raw == null) return const ClassSetupBook();
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const ClassSetupBook();
      final g = m['groups'];
      final p = m['program_seats'];
      return ClassSetupBook(
        groups: {if (g is Map) for (final e in g.entries) if (e.key is String) e.key as String: GroupSetup.fromJson(e.value)},
        programSeats: {
          if (p is Map)
            for (final e in p.entries)
              if (e.key is String && e.value is int && (e.value as int) > 0) e.key as String: e.value as int,
        },
      );
    } on FormatException {
      return const ClassSetupBook();
    }
  }
}

/// True when adding one more person would go past [seats].
bool seatsFull(int? seats, int taken) => seats != null && taken >= seats;
