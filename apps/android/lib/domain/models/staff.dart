/// A person who works for the business or institution.
class StaffMember {
  const StaffMember({
    required this.id,
    required this.name,
    required this.joinedOn,
    this.phone,
    this.position,
    this.monthlySalaryMinor = 0,
    this.active = true,
  });

  final String id;
  final String name;
  final String? phone;
  final String? position;
  final DateTime joinedOn;

  /// Agreed monthly salary, in poisha. Zero means paid by the day or not set.
  final int monthlySalaryMinor;
  final bool active;

  StaffMember copyWith({
    String? name,
    String? phone,
    String? position,
    int? monthlySalaryMinor,
    bool? active,
  }) =>
      StaffMember(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        position: position ?? this.position,
        joinedOn: joinedOn,
        monthlySalaryMinor: monthlySalaryMinor ?? this.monthlySalaryMinor,
        active: active ?? this.active,
      );
}

enum StaffAttendanceStatus { present, absent, leave, halfDay }

/// One day's attendance for one staff member. A later mark for the same day
/// replaces the earlier one.
class StaffAttendance {
  const StaffAttendance({required this.staffId, required this.day, required this.status});

  final String staffId;

  /// Local calendar day, time ignored.
  final DateTime day;
  final StaffAttendanceStatus status;
}

/// Why money went to a staff member. Every payment is saved as an expense
/// under the salary head, so the shared accounts report counts it once.
enum StaffPaymentKind { salary, advance, bonus }

/// Reference stored on the expense: `staff:<staffId>:<yyyy-mm>:<kind>`.
String staffPaymentReference(String staffId, DateTime month, StaffPaymentKind kind) =>
    'staff:$staffId:${month.year.toString().padLeft(4, '0')}-${month.month.toString().padLeft(2, '0')}:${kind.name}';

/// The staff id, month and kind a reference names, or null for anything else.
({String staffId, DateTime month, StaffPaymentKind kind})? parseStaffPaymentReference(String? reference) {
  if (reference == null || !reference.startsWith('staff:')) return null;
  final parts = reference.split(':');
  if (parts.length != 4) return null;
  final ym = parts[2].split('-');
  if (ym.length != 2) return null;
  final year = int.tryParse(ym[0]);
  final month = int.tryParse(ym[1]);
  final kind = StaffPaymentKind.values.where((k) => k.name == parts[3]).firstOrNull;
  if (year == null || month == null || month < 1 || month > 12 || kind == null) return null;
  return (staffId: parts[1], month: DateTime(year, month), kind: kind);
}
