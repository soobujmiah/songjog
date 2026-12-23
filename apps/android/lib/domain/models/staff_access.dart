import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../workspace/workspace_profile.dart';

/// A starting set of permissions; the owner can change any of them.
enum StaffRole { manager, cashier, receptionist, teacher, doctor, assistant }

/// Modules each role starts with. Only modules the workspace has are kept.
Set<WorkspaceModule> roleModules(StaffRole role) => switch (role) {
      StaffRole.manager => {
          for (final m in WorkspaceModule.values)
            if (m != WorkspaceModule.staff) m,
        },
      StaffRole.cashier => {
          WorkspaceModule.sales,
          WorkspaceModule.serviceSales,
          WorkspaceModule.collections,
          WorkspaceModule.customers,
          WorkspaceModule.products,
        },
      StaffRole.receptionist => {
          WorkspaceModule.people,
          WorkspaceModule.appointments,
          WorkspaceModule.collections,
          WorkspaceModule.groups,
          WorkspaceModule.notices,
        },
      StaffRole.teacher => {
          WorkspaceModule.people,
          WorkspaceModule.groups,
          WorkspaceModule.attendance,
          WorkspaceModule.routine,
          WorkspaceModule.exams,
          WorkspaceModule.notices,
        },
      StaffRole.doctor => {
          WorkspaceModule.people,
          WorkspaceModule.appointments,
          WorkspaceModule.prescriptions,
        },
      StaffRole.assistant => {
          WorkspaceModule.attendance,
          WorkspaceModule.appointments,
        },
    };

/// Hash of a PIN with its salt. Never keep the PIN itself.
String hashPin(String salt, String pin) => sha256.convert(utf8.encode('$salt:$pin')).toString();

String newSalt([Random? random]) {
  final r = random ?? Random.secure();
  return base64UrlEncode([for (var i = 0; i < 16; i++) r.nextInt(256)]);
}

/// A PIN is 4 to 6 digits.
bool validPin(String pin) => RegExp(r'^[0-9]{4,6}$').hasMatch(pin);

/// What one staff member may do when they use this phone. Staff never edit
/// or delete saved records or money entries, never open settings, backup,
/// staff and pay, and never see the accounts report: those stay with the
/// owner.
class StaffAccess {
  const StaffAccess({
    required this.staffId,
    required this.name,
    required this.role,
    required this.modules,
    required this.salt,
    required this.pinHash,
    this.seeTotals = false,
    this.refunds = false,
    this.active = true,
  });

  final String staffId;
  final String name;
  final StaffRole role;
  final Set<WorkspaceModule> modules;
  final String salt;
  final String pinHash;

  /// Sees the day's totals on the home screen.
  final bool seeTotals;

  /// May take back sold goods (a new money entry, never an edit).
  final bool refunds;
  final bool active;

  bool checks(String pin) => hashPin(salt, pin) == pinHash;

  StaffAccess copyWith({
    String? name,
    StaffRole? role,
    Set<WorkspaceModule>? modules,
    String? salt,
    String? pinHash,
    bool? seeTotals,
    bool? refunds,
    bool? active,
  }) =>
      StaffAccess(
        staffId: staffId,
        name: name ?? this.name,
        role: role ?? this.role,
        modules: modules ?? this.modules,
        salt: salt ?? this.salt,
        pinHash: pinHash ?? this.pinHash,
        seeTotals: seeTotals ?? this.seeTotals,
        refunds: refunds ?? this.refunds,
        active: active ?? this.active,
      );

  Map<String, Object?> toJson() => {
        'staff_id': staffId,
        'name': name,
        'role': role.name,
        'modules': [for (final m in modules) m.name],
        'salt': salt,
        'pin_hash': pinHash,
        'see_totals': seeTotals,
        'refunds': refunds,
        'active': active,
      };

  static StaffAccess? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['staff_id'];
    final salt = raw['salt'];
    final hash = raw['pin_hash'];
    if (id is! String || salt is! String || hash is! String) return null;
    final role = StaffRole.values.where((r) => r.name == raw['role']).firstOrNull ?? StaffRole.assistant;
    final names = raw['modules'];
    return StaffAccess(
      staffId: id,
      name: raw['name'] is String ? raw['name'] as String : '',
      role: role,
      modules: {
        if (names is List)
          for (final m in WorkspaceModule.values)
            if (names.contains(m.name) && m != WorkspaceModule.staff) m,
      },
      salt: salt,
      pinHash: hash,
      seeTotals: raw['see_totals'] == true,
      refunds: raw['refunds'] == true,
      active: raw['active'] != false,
    );
  }
}

/// Every staff member's access plus the owner's PIN, kept together.
class StaffAccessBook {
  const StaffAccessBook({this.ownerSalt, this.ownerPinHash, this.people = const []});

  static const storageKey = 'staff_access';

  final String? ownerSalt;
  final String? ownerPinHash;
  final List<StaffAccess> people;

  bool get hasOwnerPin => ownerSalt != null && ownerPinHash != null;
  bool ownerChecks(String pin) => hasOwnerPin && hashPin(ownerSalt!, pin) == ownerPinHash;

  StaffAccess? of(String staffId) => people.where((p) => p.staffId == staffId).firstOrNull;

  StaffAccessBook withOwnerPin(String pin, {Random? random}) {
    final salt = newSalt(random);
    return StaffAccessBook(ownerSalt: salt, ownerPinHash: hashPin(salt, pin), people: people);
  }

  StaffAccessBook put(StaffAccess access) => StaffAccessBook(
        ownerSalt: ownerSalt,
        ownerPinHash: ownerPinHash,
        people: [for (final p in people) if (p.staffId != access.staffId) p, access],
      );

  String encode() => jsonEncode({
        'owner_salt': ownerSalt,
        'owner_pin_hash': ownerPinHash,
        'people': [for (final p in people) p.toJson()],
      });

  static StaffAccessBook decode(String? raw) {
    if (raw == null) return const StaffAccessBook();
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const StaffAccessBook();
      final people = m['people'];
      return StaffAccessBook(
        ownerSalt: m['owner_salt'] is String ? m['owner_salt'] as String : null,
        ownerPinHash: m['owner_pin_hash'] is String ? m['owner_pin_hash'] as String : null,
        people: [
          if (people is List)
            for (final p in people) ?StaffAccess.fromJson(p),
        ],
      );
    } on FormatException {
      return const StaffAccessBook();
    }
  }
}
