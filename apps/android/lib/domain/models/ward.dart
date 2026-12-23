import 'dart:convert';

enum BedKind { general, cabin, icu }

/// One bed or cabin, with its daily rent.
class Bed {
  const Bed({required this.id, required this.label, required this.ward, required this.dailyMinor, this.kind = BedKind.general, this.active = true});

  final String id;
  final String label;
  final String ward;
  final int dailyMinor;
  final BedKind kind;
  final bool active;

  Bed copyWith({String? label, String? ward, int? dailyMinor, BedKind? kind, bool? active}) => Bed(
        id: id,
        label: label ?? this.label,
        ward: ward ?? this.ward,
        dailyMinor: dailyMinor ?? this.dailyMinor,
        kind: kind ?? this.kind,
        active: active ?? this.active,
      );

  Map<String, Object?> toJson() =>
      {'id': id, 'label': label, 'ward': ward, 'daily': dailyMinor, 'kind': kind.name, 'active': active};

  static Bed? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String || raw['label'] is! String || raw['daily'] is! int) return null;
    return Bed(
      id: raw['id'] as String,
      label: raw['label'] as String,
      ward: raw['ward'] is String ? raw['ward'] as String : '',
      dailyMinor: (raw['daily'] as int).clamp(0, 1 << 40),
      kind: BedKind.values.where((k) => k.name == raw['kind']).firstOrNull ?? BedKind.general,
      active: raw['active'] != false,
    );
  }
}

/// A patient's stay in a bed. The rent is charged once, on discharge.
class Admission {
  const Admission({
    required this.id,
    required this.bedId,
    required this.personId,
    required this.admittedAt,
    required this.dailyMinor,
    this.dischargedAt,
    this.note,
    this.chargedMinor,
  });

  final String id;
  final String bedId;
  final String personId;
  final DateTime admittedAt;

  /// The bed's rent when the patient came in; later rate changes don't apply.
  final int dailyMinor;
  final DateTime? dischargedAt;
  final String? note;

  /// What was charged on discharge.
  final int? chargedMinor;

  bool get open => dischargedAt == null;

  Map<String, Object?> toJson() => {
        'id': id,
        'bed': bedId,
        'person': personId,
        'in': admittedAt.toIso8601String(),
        'daily': dailyMinor,
        'out': dischargedAt?.toIso8601String(),
        'note': note,
        'charged': chargedMinor,
      };

  static Admission? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String || raw['bed'] is! String || raw['person'] is! String || raw['daily'] is! int) {
      return null;
    }
    final admitted = DateTime.tryParse('${raw['in']}');
    if (admitted == null) return null;
    return Admission(
      id: raw['id'] as String,
      bedId: raw['bed'] as String,
      personId: raw['person'] as String,
      admittedAt: admitted,
      dailyMinor: raw['daily'] as int,
      dischargedAt: raw['out'] is String ? DateTime.tryParse(raw['out'] as String) : null,
      note: raw['note'] is String ? raw['note'] as String : null,
      chargedMinor: raw['charged'] is int ? raw['charged'] as int : null,
    );
  }
}

/// Days to charge for a stay: any part of a day counts, and the least is one.
int stayDays(DateTime from, DateTime to) {
  final hours = to.difference(from).inMinutes / 60;
  if (hours <= 24) return 1;
  return (hours / 24).ceil();
}

/// One ambulance trip; the fee is charged to the patient.
class AmbulanceTrip {
  const AmbulanceTrip({
    required this.id,
    required this.personId,
    required this.at,
    required this.from,
    required this.to,
    required this.feeMinor,
    this.vehicle,
    this.driver,
    this.note,
  });

  final String id;
  final String personId;
  final DateTime at;
  final String from;
  final String to;
  final int feeMinor;
  final String? vehicle;
  final String? driver;
  final String? note;

  Map<String, Object?> toJson() => {
        'id': id,
        'person': personId,
        'at': at.toIso8601String(),
        'from': from,
        'to': to,
        'fee': feeMinor,
        'vehicle': vehicle,
        'driver': driver,
        'note': note,
      };

  static AmbulanceTrip? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String || raw['person'] is! String || raw['fee'] is! int) return null;
    final at = DateTime.tryParse('${raw['at']}');
    if (at == null) return null;
    String? text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
    return AmbulanceTrip(
      id: raw['id'] as String,
      personId: raw['person'] as String,
      at: at,
      from: '${raw['from'] ?? ''}',
      to: '${raw['to'] ?? ''}',
      feeMinor: raw['fee'] as int,
      vehicle: text(raw['vehicle']),
      driver: text(raw['driver']),
      note: text(raw['note']),
    );
  }
}

/// Beds, stays and ambulance trips.
class WardBook {
  const WardBook({this.beds = const [], this.admissions = const [], this.trips = const []});

  static const storageKey = 'ward_book';

  final List<Bed> beds;
  final List<Admission> admissions;
  final List<AmbulanceTrip> trips;

  Admission? occupant(String bedId) => admissions.where((a) => a.bedId == bedId && a.open).firstOrNull;

  int get occupied => beds.where((b) => b.active && occupant(b.id) != null).length;
  int get activeBeds => beds.where((b) => b.active).length;

  List<String> get wards => [
        for (final w in {for (final b in beds) if (b.active) b.ward}) w,
      ]..sort();

  WardBook withBed(Bed bed) {
    final list = [...beds];
    final i = list.indexWhere((b) => b.id == bed.id);
    i < 0 ? list.add(bed) : list[i] = bed;
    return WardBook(beds: list, admissions: admissions, trips: trips);
  }

  WardBook withAdmission(Admission a) {
    final list = [...admissions];
    final i = list.indexWhere((x) => x.id == a.id);
    i < 0 ? list.add(a) : list[i] = a;
    return WardBook(beds: beds, admissions: list, trips: trips);
  }

  WardBook withTrip(AmbulanceTrip trip) => WardBook(beds: beds, admissions: admissions, trips: [...trips, trip]);

  String encode() => jsonEncode({
        'beds': [for (final b in beds) b.toJson()],
        'admissions': [for (final a in admissions) a.toJson()],
        'trips': [for (final t in trips) t.toJson()],
      });

  static WardBook decode(String? raw) {
    if (raw == null) return const WardBook();
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const WardBook();
      List<T> list<T>(Object? v, T? Function(Object?) f) => [if (v is List) for (final e in v) ?f(e)];
      return WardBook(
        beds: list(m['beds'], Bed.fromJson),
        admissions: list(m['admissions'], Admission.fromJson),
        trips: list(m['trips'], AmbulanceTrip.fromJson),
      );
    } on FormatException {
      return const WardBook();
    }
  }
}
