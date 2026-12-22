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
    this.programId,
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

  /// The fee-based course or program the person is admitted to, if any.
  final String? programId;

  Person copyWith({bool? active, String? groupId, String? programId}) => Person(
        id: id,
        name: name,
        createdAt: createdAt,
        phone: phone,
        guardianName: guardianName,
        groupId: groupId ?? this.groupId,
        identifier: identifier,
        note: note,
        active: active ?? this.active,
        programId: programId ?? this.programId,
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
    this.dueAt,
  });

  final String id;
  final String personId;

  /// When the amount falls due; null means due immediately. Future
  /// installments are scheduled but not yet counted as outstanding.
  final DateTime? dueAt;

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

  /// Charged amounts already due at [now] (scheduled installments excluded).
  int dueChargedMinor(DateTime now) => charges
      .where((c) => c.dueAt == null || !c.dueAt!.isAfter(now))
      .fold(0, (sum, c) => sum + c.amountMinor);

  /// What is owed right now; negative means paid ahead.
  int dueNowMinor(DateTime now) => dueChargedMinor(now) - collectedMinor;

  /// Installments scheduled after [now].
  int upcomingMinor(DateTime now) => chargedMinor - dueChargedMinor(now);
}

/// A fee-based course or program run by the institution, for example a
/// two-year Community Paramedic course. Admission creates the fee schedule.
class Program {
  const Program({
    required this.id,
    required this.name,
    required this.durationMonths,
    required this.courseFeeMinor,
    required this.installments,
    this.admissionFeeMinor = 0,
    this.note,
    this.active = true,
  });

  final String id;
  final String name;
  final int durationMonths;

  /// Total tuition for the whole program, split into [installments].
  final int courseFeeMinor;
  final int installments;

  /// One-time admission fee charged on admission day.
  final int admissionFeeMinor;
  final String? note;
  final bool active;

  int get totalFeeMinor => courseFeeMinor + admissionFeeMinor;
}

/// One scheduled amount in a program's fee plan.
class FeeInstallment {
  const FeeInstallment({required this.number, required this.amountMinor, required this.dueAt});

  /// 0 for the admission fee, then 1..n.
  final int number;
  final int amountMinor;
  final DateTime dueAt;
}

/// Splits a program's fees into a schedule starting on [admittedOn]:
/// the admission fee that day, then equal installments spread across the
/// program's months (the last one absorbs any remainder, so the total is
/// exact to the poisha).
List<FeeInstallment> feeSchedule(Program program, DateTime admittedOn) {
  final start = DateTime(admittedOn.year, admittedOn.month, admittedOn.day);
  final schedule = <FeeInstallment>[];
  if (program.admissionFeeMinor > 0) {
    schedule.add(FeeInstallment(number: 0, amountMinor: program.admissionFeeMinor, dueAt: start));
  }
  final count = program.installments < 1 ? 1 : program.installments;
  if (program.courseFeeMinor > 0) {
    final base = program.courseFeeMinor ~/ count;
    final remainder = program.courseFeeMinor - base * count;
    final months = program.durationMonths < 1 ? 1 : program.durationMonths;
    final step = months ~/ count < 1 ? 1 : months ~/ count;
    for (var i = 0; i < count; i++) {
      final month = start.month + i * step;
      final due = DateTime(start.year, month, 1);
      final lastDay = DateTime(due.year, due.month + 1, 0).day;
      schedule.add(FeeInstallment(
        number: i + 1,
        amountMinor: base + (i == count - 1 ? remainder : 0),
        dueAt: DateTime(due.year, due.month, start.day > lastDay ? lastDay : start.day),
      ));
    }
  }
  return schedule;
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
