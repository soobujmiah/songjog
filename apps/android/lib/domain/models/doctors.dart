import 'dart:convert';

/// A doctor who sees patients here, with the weekdays they sit.
class Doctor {
  const Doctor({required this.id, required this.name, this.specialty, this.days = const {}, this.hours, this.feeMinor});

  final String id;
  final String name;
  final String? specialty;

  /// DateTime.monday .. DateTime.sunday. Empty means every day.
  final Set<int> days;

  /// Visiting hours as written, such as "4 PM to 8 PM".
  final String? hours;
  final int? feeMinor;

  bool sitsOn(DateTime day) => days.isEmpty || days.contains(day.weekday);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'specialty': specialty, 'days': days.toList()..sort(), 'hours': hours, 'fee': feeMinor};

  static Doctor? fromJson(Object? r) {
    if (r is! Map || r['id'] is! String || r['name'] is! String || (r['name'] as String).trim().isEmpty) return null;
    String? s(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    return Doctor(
      id: r['id'] as String,
      name: (r['name'] as String).trim(),
      specialty: s(r['specialty']),
      days: {if (r['days'] is List) for (final d in r['days'] as List) if (d is int && d >= 1 && d <= 7) d},
      hours: s(r['hours']),
      feeMinor: r['fee'] is int && (r['fee'] as int) > 0 ? r['fee'] as int : null,
    );
  }
}

/// The doctor list, and which doctor each appointment is with.
class DoctorBook {
  const DoctorBook({this.doctors = const [], this.assigned = const {}});

  static const storageKey = 'doctors';

  final List<Doctor> doctors;

  /// Appointment id to doctor id.
  final Map<String, String> assigned;

  Doctor? byId(String? id) => id == null ? null : doctors.where((d) => d.id == id).firstOrNull;
  Doctor? forAppointment(String appointmentId) => byId(assigned[appointmentId]);

  DoctorBook save(Doctor d) => DoctorBook(doctors: [for (final x in doctors) if (x.id != d.id) x, d], assigned: assigned);

  /// Removes a doctor; their past appointments keep no doctor name.
  DoctorBook remove(String id) => DoctorBook(
        doctors: [for (final x in doctors) if (x.id != id) x],
        assigned: {for (final e in assigned.entries) if (e.value != id) e.key: e.value},
      );

  DoctorBook assign(String appointmentId, String? doctorId) {
    final next = {...assigned}..remove(appointmentId);
    if (doctorId != null) next[appointmentId] = doctorId;
    return DoctorBook(doctors: doctors, assigned: next);
  }

  String encode() => jsonEncode({'doctors': [for (final d in doctors) d.toJson()], 'assigned': assigned});

  static DoctorBook decode(String? raw) {
    if (raw == null || raw.isEmpty) return const DoctorBook();
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const DoctorBook();
      final a = m['assigned'];
      return DoctorBook(
        doctors: [if (m['doctors'] is List) for (final d in m['doctors'] as List) ?Doctor.fromJson(d)],
        assigned: {if (a is Map) for (final e in a.entries) if (e.key is String && e.value is String) e.key as String: e.value as String},
      );
    } on FormatException {
      return const DoctorBook();
    }
  }
}

/// Serial numbers for a day's appointments, in time order, starting at 1,
/// counted separately for each doctor (appointments with no doctor share
/// one count).
Map<String, int> dailySerials(List<(String, DateTime)> appointments, DoctorBook book) {
  final sorted = [...appointments]..sort((a, b) => a.$2.compareTo(b.$2));
  final counters = <String, int>{};
  final serials = <String, int>{};
  for (final (id, _) in sorted) {
    final doctor = book.assigned[id] ?? '';
    counters[doctor] = (counters[doctor] ?? 0) + 1;
    serials[id] = counters[doctor]!;
  }
  return serials;
}
