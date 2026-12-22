import '../models/business_profile.dart';

/// Which dashboard a workspace gets. The family is derived from the
/// organization type chosen at onboarding, so a school never sees a
/// shopkeeper's sales dashboard and a shop never sees attendance.
enum DashboardFamily { commerce, service, education, healthcare, organization }

/// Feature modules a dashboard may offer. Presentation only: when connected
/// features exist, the server remains the authority on what a user may do.
enum WorkspaceModule {
  sales,
  serviceSales,
  expenses,
  purchases,
  customers,
  products,
  people,
  groups,
  attendance,
  collections,
  appointments,

  /// Fee-based courses with fee schedules (training and medical institutes).
  programs,

  /// Online courses (LMS) published to the platform.
  onlineCourses,

  /// Notice board for everyone or one class or group.
  notices,

  /// Weekly class routine.
  routine,

  /// Exams, marks, grades and marksheets.
  exams,

  /// Testimonials and other certificates with running serials.
  certificates,

  /// Prescriptions, printable and dispensed from the medicine store.
  prescriptions,

  /// Medicine store with stock movements and low-stock warnings.
  medicineStore,
}

/// The kind of person an institution keeps records for.
enum PersonKind { student, patient, member }

/// Type-driven configuration for one workspace.
class WorkspaceProfile {
  const WorkspaceProfile({
    required this.family,
    required this.modules,
    this.personKind,
  });

  final DashboardFamily family;
  final List<WorkspaceModule> modules;

  /// Set for families that keep person records (education, healthcare,
  /// organization).
  final PersonKind? personKind;

  bool has(WorkspaceModule module) => modules.contains(module);

  /// True for families served by the institution dashboard rather than the
  /// sales-first owner dashboard.
  bool get isInstitution => personKind != null;
}

/// Maps every [BusinessType] to exactly one [WorkspaceProfile].
///
/// Extending the product with a new organization type means adding the enum
/// value and one case here; the exhaustive switch makes the compiler reject a
/// type that has no dashboard.
class WorkspaceProfileRegistry {
  const WorkspaceProfileRegistry._();

  static const commerce = WorkspaceProfile(
    family: DashboardFamily.commerce,
    modules: [
      WorkspaceModule.sales,
      WorkspaceModule.expenses,
      WorkspaceModule.purchases,
      WorkspaceModule.customers,
      WorkspaceModule.products,
    ],
  );

  static const service = WorkspaceProfile(
    family: DashboardFamily.service,
    modules: [
      WorkspaceModule.sales,
      WorkspaceModule.serviceSales,
      WorkspaceModule.expenses,
      WorkspaceModule.purchases,
      WorkspaceModule.customers,
      WorkspaceModule.products,
    ],
  );

  static const education = WorkspaceProfile(
    family: DashboardFamily.education,
    personKind: PersonKind.student,
    modules: [
      WorkspaceModule.people,
      WorkspaceModule.programs,
      WorkspaceModule.groups,
      WorkspaceModule.attendance,
      WorkspaceModule.collections,
      WorkspaceModule.notices,
      WorkspaceModule.routine,
      WorkspaceModule.exams,
      WorkspaceModule.certificates,
      WorkspaceModule.onlineCourses,
      WorkspaceModule.expenses,
    ],
  );

  static const healthcare = WorkspaceProfile(
    family: DashboardFamily.healthcare,
    personKind: PersonKind.patient,
    modules: [
      WorkspaceModule.people,
      WorkspaceModule.appointments,
      WorkspaceModule.prescriptions,
      WorkspaceModule.medicineStore,
      WorkspaceModule.collections,
      WorkspaceModule.notices,
      WorkspaceModule.expenses,
    ],
  );

  static const organization = WorkspaceProfile(
    family: DashboardFamily.organization,
    personKind: PersonKind.member,
    modules: [
      WorkspaceModule.people,
      WorkspaceModule.groups,
      WorkspaceModule.attendance,
      WorkspaceModule.collections,
      WorkspaceModule.notices,
      WorkspaceModule.certificates,
      WorkspaceModule.expenses,
    ],
  );

  static WorkspaceProfile forType(BusinessType type) {
    switch (type) {
      case BusinessType.generalShop:
      case BusinessType.retail:
      case BusinessType.wholesale:
      case BusinessType.restaurant:
      case BusinessType.pharmacy:
      case BusinessType.mfsRecharge:
      case BusinessType.onlineBusiness:
      case BusinessType.manufacturing:
      case BusinessType.agriculture:
      case BusinessType.other:
        return commerce;
      case BusinessType.service:
      case BusinessType.professionalService:
      case BusinessType.computerMobileService:
      case BusinessType.printingDigital:
        return service;
      case BusinessType.institution:
      case BusinessType.school:
      case BusinessType.college:
      case BusinessType.coaching:
      case BusinessType.trainingCenter:
        return education;
      case BusinessType.healthcareInstitution:
        return healthcare;
      case BusinessType.nonprofit:
      case BusinessType.association:
        return organization;
    }
  }

  /// Resolves a saved profile. An "other" type chosen under the institution
  /// kind is treated as an organization, not a shop.
  static WorkspaceProfile forProfile(BusinessProfile profile) {
    if (profile.businessType == BusinessType.other &&
        profile.workspaceKind == WorkspaceKind.institution) {
      return organization;
    }
    return forType(profile.businessType);
  }
}
