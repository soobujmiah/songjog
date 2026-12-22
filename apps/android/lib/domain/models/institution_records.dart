/// Local records kept by institution workspaces (schools, coaching and
/// training centres, healthcare institutions, associations and nonprofits).
///
/// Money is always integer minor units (paisa). Charges and collections are
/// append-only: a mistake is corrected by a new, opposite entry rather than
/// by editing or deleting history.
library;

class Person {
  const Person({
    required this.id,
    required this.name,
    required this.createdAt,
    this.phone,
    this.guardianName,
    this.groupId,
    this.identifier,
    this.note,
    this.active = true,
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final String? phone;

  /// Guardian (students) or emergency contact (patients).
  final String? guardianName;
  final String? groupId;

  /// Roll number, patient number or membership number.
  final String? identifier;
  final String? note;

  /// Archived people stay in history but leave everyday lists.
  final bool active;

  Person copyWith({bool? active, String? groupId}) => Person(
        id: id,
        name: name,
        createdAt: createdAt,
        phone: phone,
        guardianName: guardianName,
        groupId: groupId ?? this.groupId,
        identifier: identifier,
        note: note,
        active: active ?? this.active,
      );
}

/// A class, section, batch, department or committee.
class PersonGroup {
  const PersonGroup({required this.id, required this.name, this.note});

  final String id;
  final String name;
  final String? note;
}

enum AttendanceStatus { present, absent, late, leave }

class AttendanceEntry {
  const AttendanceEntry({
    required this.personId,
    required this.day,
    required this.status,
  });

  final String personId;

  /// Calendar day at local midnight.
  final DateTime day;
  final AttendanceStatus status;
}

/// Money a person owes (tuition fee, consultation bill, membership dues).
class Charge {
  const Charge({
    required this.id,
    required this.personId,
    required this.amountMinor,
    required this.purpose,
    required this.createdAt,
  });

  final String id;
  final String personId;

  /// Positive adds to what is owed; negative is a waiver or correction.
  final int amountMinor;
  final String purpose;
  final DateTime createdAt;
}

enum CollectionMethod { cash, bank, mobileFinancialService, other }

/// Money received from a person.
class Collection {
  const Collection({
    required this.id,
    required this.personId,
    required this.amountMinor,
    required this.purpose,
    required this.method,
    required this.createdAt,
  });

  final String id;
  final String personId;

  /// Positive is money received; negative is a refund or correction.
  final int amountMinor;
  final String purpose;
  final CollectionMethod method;
  final DateTime createdAt;
}

enum AppointmentStatus { scheduled, completed, cancelled, missed }

class Appointment {
  const Appointment({
    required this.id,
    required this.personId,
    required this.scheduledAt,
    required this.status,
    this.note,
  });

  final String id;
  final String personId;
  final DateTime scheduledAt;
  final AppointmentStatus status;
  final String? note;

  Appointment withStatus(AppointmentStatus next) => Appointment(
        id: id,
        personId: personId,
        scheduledAt: scheduledAt,
        status: next,
        note: note,
      );
}

/// A person's account: everything charged and collected, oldest first.
class PersonLedger {
  const PersonLedger({required this.charges, required this.collections});

  final List<Charge> charges;
  final List<Collection> collections;

  int get chargedMinor => charges.fold(0, (sum, c) => sum + c.amountMinor);
  int get collectedMinor => collections.fold(0, (sum, c) => sum + c.amountMinor);

  /// Positive: still owed. Negative: paid in advance.
  int get balanceMinor => chargedMinor - collectedMinor;
}

class InstitutionSummary {
  const InstitutionSummary({
    required this.activePeople,
    required this.groups,
    required this.collectedMinor,
    required this.outstandingMinor,
    required this.attendancePresent,
    required this.attendanceMarked,
    required this.appointmentsToday,
    required this.appointmentsPending,
  });

  final int activePeople;
  final int groups;

  /// Collected within the requested period.
  final int collectedMinor;

  /// All-time amount still owed across people (advances are not netted
  /// against other people's dues).
  final int outstandingMinor;

  /// Present (including late) and total marked for the requested day.
  final int attendancePresent;
  final int attendanceMarked;
  final int appointmentsToday;

  /// Today's appointments still scheduled.
  final int appointmentsPending;
}
