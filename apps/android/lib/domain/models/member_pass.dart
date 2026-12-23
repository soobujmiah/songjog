import 'dart:convert';

/// One money line on a member's account.
class PassMoney {
  const PassMoney({required this.purpose, required this.amountMinor, required this.at, this.method, this.receiptNo, this.dueAt});

  final String purpose;
  final int amountMinor;
  final DateTime at;
  final DateTime? dueAt;

  /// For a payment: cash, bank, mobileFinancialService or other.
  final String? method;
  final String? receiptNo;

  Map<String, Object?> toJson() =>
      {'purpose': purpose, 'amount': amountMinor, 'at': at.toIso8601String(), 'due': dueAt?.toIso8601String(), 'method': method, 'receipt': receiptNo};

  static PassMoney? fromJson(Object? r) {
    if (r is! Map || r['amount'] is! int) return null;
    final at = DateTime.tryParse('${r['at']}');
    if (at == null) return null;
    return PassMoney(
      purpose: r['purpose'] is String ? r['purpose'] as String : '',
      amountMinor: r['amount'] as int,
      at: at,
      dueAt: r['due'] is String ? DateTime.tryParse(r['due'] as String) : null,
      method: r['method'] is String ? r['method'] as String : null,
      receiptNo: r['receipt'] is String ? r['receipt'] as String : null,
    );
  }
}

/// One exam's marks for the member.
class PassResult {
  const PassResult({required this.exam, required this.heldOn, required this.subjects});

  final String exam;
  final DateTime heldOn;

  /// Subject, marks obtained (null when absent), full marks, grade letter.
  final List<(String, double?, int, String)> subjects;

  Map<String, Object?> toJson() => {
        'exam': exam,
        'held': heldOn.toIso8601String(),
        'subjects': [for (final s in subjects) {'name': s.$1, 'got': s.$2, 'full': s.$3, 'grade': s.$4}],
      };

  static PassResult? fromJson(Object? r) {
    if (r is! Map || r['exam'] is! String) return null;
    final held = DateTime.tryParse('${r['held']}');
    if (held == null) return null;
    final subs = r['subjects'];
    return PassResult(exam: r['exam'] as String, heldOn: held, subjects: [
      if (subs is List)
        for (final s in subs)
          if (s is Map && s['name'] is String && s['full'] is int)
            (s['name'] as String, (s['got'] as num?)?.toDouble(), s['full'] as int, s['grade'] is String ? s['grade'] as String : ''),
    ]);
  }
}

/// A class period.
class PassPeriod {
  const PassPeriod({required this.weekday, required this.startMinute, required this.endMinute, required this.subject, this.teacher});

  final int weekday;
  final int startMinute;
  final int endMinute;
  final String subject;
  final String? teacher;

  Map<String, Object?> toJson() => {'day': weekday, 'start': startMinute, 'end': endMinute, 'subject': subject, 'teacher': teacher};

  static PassPeriod? fromJson(Object? r) {
    if (r is! Map || r['day'] is! int || r['start'] is! int || r['end'] is! int || r['subject'] is! String) return null;
    return PassPeriod(
      weekday: r['day'] as int,
      startMinute: r['start'] as int,
      endMinute: r['end'] as int,
      subject: r['subject'] as String,
      teacher: r['teacher'] is String ? r['teacher'] as String : null,
    );
  }
}

/// A notice, or a day off when [to] is set.
class PassNotice {
  const PassNotice({required this.title, required this.body, required this.at, this.offFrom, this.offTo});

  final String title;
  final String body;
  final DateTime at;
  final DateTime? offFrom;
  final DateTime? offTo;

  Map<String, Object?> toJson() =>
      {'title': title, 'body': body, 'at': at.toIso8601String(), 'off_from': offFrom?.toIso8601String(), 'off_to': offTo?.toIso8601String()};

  static PassNotice? fromJson(Object? r) {
    if (r is! Map || r['title'] is! String) return null;
    final at = DateTime.tryParse('${r['at']}');
    if (at == null) return null;
    return PassNotice(
      title: r['title'] as String,
      body: r['body'] is String ? r['body'] as String : '',
      at: at,
      offFrom: r['off_from'] is String ? DateTime.tryParse(r['off_from'] as String) : null,
      offTo: r['off_to'] is String ? DateTime.tryParse(r['off_to'] as String) : null,
    );
  }
}

/// Everything an organization shares with one person it serves (a student,
/// patient, member or customer): their dues and payments, results, class
/// routine, notices and appointments.
///
/// Today the organization sends it as a file. When the online service is
/// switched on, the same record comes from the server with a join code, so
/// the screens that show it stay the same.
class MemberPass {
  const MemberPass({
    required this.orgId,
    required this.orgName,
    required this.orgType,
    required this.personId,
    required this.personName,
    required this.issuedAt,
    this.orgPhone,
    this.orgAddress,
    this.personKind = 'student',
    this.identifier,
    this.groupName,
    this.charges = const [],
    this.payments = const [],
    this.results = const [],
    this.routine = const [],
    this.notices = const [],
    this.appointments = const [],
  });

  static const format = 'songjog.member_pass';
  static const version = 1;
  static const storageKey = 'member_passes';

  final String orgId;
  final String orgName;

  /// The organization's type name, such as school or healthcareInstitution.
  final String orgType;
  final String? orgPhone;
  final String? orgAddress;
  final String personId;
  final String personName;

  /// student, patient or member.
  final String personKind;
  final String? identifier;
  final String? groupName;
  final DateTime issuedAt;
  final List<PassMoney> charges;
  final List<PassMoney> payments;
  final List<PassResult> results;
  final List<PassPeriod> routine;
  final List<PassNotice> notices;
  final List<DateTime> appointments;

  /// The same person at the same organization.
  String get key => '$orgId/$personId';

  int dueMinor(DateTime now) {
    final charged = charges.where((c) => c.dueAt == null || !c.dueAt!.isAfter(now)).fold(0, (s, c) => s + c.amountMinor);
    final paid = payments.fold(0, (s, p) => s + p.amountMinor);
    return charged - paid;
  }

  int get paidMinor => payments.fold(0, (s, p) => s + p.amountMinor);

  Map<String, Object?> toJson() => {
        'format': format,
        'version': version,
        'org': {'id': orgId, 'name': orgName, 'type': orgType, 'phone': orgPhone, 'address': orgAddress},
        'person': {'id': personId, 'name': personName, 'kind': personKind, 'identifier': identifier, 'group': groupName},
        'issued': issuedAt.toIso8601String(),
        'charges': [for (final c in charges) c.toJson()],
        'payments': [for (final p in payments) p.toJson()],
        'results': [for (final r in results) r.toJson()],
        'routine': [for (final r in routine) r.toJson()],
        'notices': [for (final n in notices) n.toJson()],
        'appointments': [for (final a in appointments) a.toIso8601String()],
      };

  String encode() => jsonEncode(toJson());

  /// Reads a shared file. Returns null when it is not a member pass or is
  /// damaged, so a wrong file is turned away rather than half read.
  static MemberPass? decode(String raw) {
    try {
      return fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  static MemberPass? fromJson(Object? m) {
    if (m is! Map || m['format'] != format || m['version'] is! int || (m['version'] as int) > version) return null;
    final org = m['org'];
    final person = m['person'];
    final issued = DateTime.tryParse('${m['issued']}');
    if (org is! Map || person is! Map || issued == null) return null;
    if (org['id'] is! String || org['name'] is! String || person['id'] is! String || person['name'] is! String) return null;
    String? s(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
    List<T> list<T>(Object? v, T? Function(Object?) f) => [if (v is List) for (final x in v) ?f(x)];
    return MemberPass(
      orgId: org['id'] as String,
      orgName: org['name'] as String,
      orgType: s(org['type']) ?? 'other',
      orgPhone: s(org['phone']),
      orgAddress: s(org['address']),
      personId: person['id'] as String,
      personName: person['name'] as String,
      personKind: s(person['kind']) ?? 'student',
      identifier: s(person['identifier']),
      groupName: s(person['group']),
      issuedAt: issued,
      charges: list(m['charges'], PassMoney.fromJson),
      payments: list(m['payments'], PassMoney.fromJson),
      results: list(m['results'], PassResult.fromJson),
      routine: list(m['routine'], PassPeriod.fromJson),
      notices: list(m['notices'], PassNotice.fromJson),
      appointments: [
        if (m['appointments'] is List)
          for (final a in m['appointments'] as List)
            if (DateTime.tryParse('$a') != null) DateTime.parse('$a'),
      ],
    );
  }
}

/// The passes kept on a member's phone, newest version of each.
class MemberPassBook {
  const MemberPassBook([this.passes = const []]);

  final List<MemberPass> passes;

  /// Adds [pass], replacing an older copy for the same person and
  /// organization. An older file never overwrites a newer one.
  MemberPassBook add(MemberPass pass) {
    final existing = passes.where((p) => p.key == pass.key).firstOrNull;
    if (existing != null && existing.issuedAt.isAfter(pass.issuedAt)) return this;
    return MemberPassBook([for (final p in passes) if (p.key != pass.key) p, pass]);
  }

  MemberPassBook remove(String key) => MemberPassBook([for (final p in passes) if (p.key != key) p]);

  String encode() => jsonEncode([for (final p in passes) p.toJson()]);

  static MemberPassBook decode(String? raw) {
    if (raw == null || raw.isEmpty) return const MemberPassBook();
    try {
      final list = jsonDecode(raw);
      return MemberPassBook([if (list is List) for (final x in list) ?MemberPass.fromJson(x)]);
    } on FormatException {
      return const MemberPassBook();
    }
  }
}
