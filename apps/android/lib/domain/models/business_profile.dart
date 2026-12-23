enum WorkspaceKind { business, institution }

enum BusinessType {
  generalShop,
  retail,
  service,
  mfsRecharge,
  printingDigital,
  computerMobileService,
  restaurant,
  pharmacy,
  wholesale,
  onlineBusiness,
  institution,
  other,
  professionalService,
  manufacturing,
  agriculture,
  school,
  college,
  coaching,
  trainingCenter,
  nonprofit,
  association,
  healthcareInstitution,

  /// Technical, polytechnic, nursing, IT and similar institutes: courses by
  /// semester or session, not a coaching batch.
  institute,

  /// One person's own money: income, spending, budgets, debts and goals.
  personal,

  /// Someone who receives services: a student, guardian, patient, member or
  /// customer who sees what their organizations share with them.
  member,

  /// An academy that sells paid courses (computer, Linux, web design or any
  /// subject), with the learning centre at the front.
  courseAcademy,
}

class BusinessProfile {
  const BusinessProfile({
    required this.id,
    required this.name,
    required this.workspaceKind,
    required this.businessType,
    this.subtype,
    this.phone,
    this.address,
  });

  final String id;
  final String name;
  final WorkspaceKind workspaceKind;
  final BusinessType businessType;
  final String? subtype;
  final String? phone;
  final String? address;

  @override
  bool operator ==(Object other) =>
      other is BusinessProfile &&
      other.id == id &&
      other.name == name &&
      other.workspaceKind == workspaceKind &&
      other.businessType == businessType &&
      other.subtype == subtype &&
      other.phone == phone &&
      other.address == address;

  @override
  int get hashCode => Object.hash(
        id,
        name,
        workspaceKind,
        businessType,
        subtype,
        phone,
        address,
      );
}
