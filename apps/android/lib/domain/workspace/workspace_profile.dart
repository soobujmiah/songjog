import '../models/business_profile.dart';

/// Which dashboard a workspace gets. The family is derived from the
/// organization type chosen at onboarding, so a school never sees a
/// shopkeeper's sales dashboard and a shop never sees attendance.
enum DashboardFamily { commerce, service, education, healthcare, organization, custom }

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

  /// Staff, their attendance and pay. Every kind of workspace has staff.
  staff,

  /// Donations with donor receipts (nonprofits).
  donations,

  /// Projects with what each raised and spent (nonprofits).
  projects,

  /// People helped and what each got (nonprofits).
  beneficiaries,

  /// Meetings with notice, attendance and minutes.
  meetings,

  /// Committee posts and their terms (associations).
  committee,

  /// Elections with candidates and results (associations).
  elections,

  /// Events with registration and fees.
  events,

  /// Hospital beds and cabins: bed map, admit and discharge with bed rent.
  beds,

  /// Ambulance trips with fees.
  ambulance,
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
      WorkspaceModule.staff,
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
      WorkspaceModule.staff,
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
      WorkspaceModule.staff,
    ],
  );

  /// Sells paid courses: the learning centre first, then the courses on
  /// sale (with fees), learners, payments and completion certificates.
  static const courseAcademy = WorkspaceProfile(
    family: DashboardFamily.education,
    personKind: PersonKind.student,
    modules: [
      WorkspaceModule.onlineCourses,
      WorkspaceModule.programs,
      WorkspaceModule.people,
      WorkspaceModule.collections,
      WorkspaceModule.certificates,
      WorkspaceModule.notices,
      WorkspaceModule.expenses,
      WorkspaceModule.staff,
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
      WorkspaceModule.beds,
      WorkspaceModule.ambulance,
      WorkspaceModule.collections,
      WorkspaceModule.notices,
      WorkspaceModule.expenses,
      WorkspaceModule.staff,
    ],
  );

  static const organization = nonprofit;

  static const nonprofit = WorkspaceProfile(
    family: DashboardFamily.organization,
    personKind: PersonKind.member,
    modules: [
      WorkspaceModule.people,
      WorkspaceModule.donations,
      WorkspaceModule.projects,
      WorkspaceModule.beneficiaries,
      WorkspaceModule.meetings,
      WorkspaceModule.events,
      WorkspaceModule.groups,
      WorkspaceModule.attendance,
      WorkspaceModule.collections,
      WorkspaceModule.notices,
      WorkspaceModule.certificates,
      WorkspaceModule.expenses,
      WorkspaceModule.staff,
    ],
  );

  static const association = WorkspaceProfile(
    family: DashboardFamily.organization,
    personKind: PersonKind.member,
    modules: [
      WorkspaceModule.people,
      WorkspaceModule.collections,
      WorkspaceModule.committee,
      WorkspaceModule.meetings,
      WorkspaceModule.elections,
      WorkspaceModule.events,
      WorkspaceModule.groups,
      WorkspaceModule.attendance,
      WorkspaceModule.notices,
      WorkspaceModule.certificates,
      WorkspaceModule.expenses,
      WorkspaceModule.staff,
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
      case BusinessType.personal:
      case BusinessType.member:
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
      case BusinessType.institute:
        return education;
      case BusinessType.courseAcademy:
        return courseAcademy;
      case BusinessType.healthcareInstitution:
        return healthcare;
      case BusinessType.nonprofit:
        return nonprofit;
      case BusinessType.association:
        return association;
    }
  }

  /// Modules an "other" organization can pick for its own dashboard.
  static const customizable = [
    WorkspaceModule.sales,
    WorkspaceModule.products,
    WorkspaceModule.expenses,
    WorkspaceModule.people,
    WorkspaceModule.groups,
    WorkspaceModule.attendance,
    WorkspaceModule.collections,
    WorkspaceModule.programs,
    WorkspaceModule.appointments,
    WorkspaceModule.notices,
    WorkspaceModule.routine,
    WorkspaceModule.exams,
    WorkspaceModule.certificates,
    WorkspaceModule.prescriptions,
    WorkspaceModule.medicineStore,
    WorkspaceModule.beds,
    WorkspaceModule.ambulance,
    WorkspaceModule.onlineCourses,
    WorkspaceModule.donations,
    WorkspaceModule.projects,
    WorkspaceModule.beneficiaries,
    WorkspaceModule.meetings,
    WorkspaceModule.committee,
    WorkspaceModule.elections,
    WorkspaceModule.events,
    WorkspaceModule.staff,
  ];

  /// A dashboard built from the modules the owner picked.
  static WorkspaceProfile custom(List<WorkspaceModule> modules) => WorkspaceProfile(
        family: DashboardFamily.custom,
        personKind: PersonKind.member,
        modules: [for (final m in customizable) if (modules.contains(m)) m],
      );

  /// Suggested starting modules for the picker.
  static List<WorkspaceModule> suggestedFor(WorkspaceKind kind) => kind == WorkspaceKind.business
      ? const [WorkspaceModule.sales, WorkspaceModule.products, WorkspaceModule.expenses]
      : const [WorkspaceModule.people, WorkspaceModule.collections, WorkspaceModule.notices, WorkspaceModule.expenses];

  /// Resolves a saved profile. An "other" type uses the modules its owner
  /// picked when there are any; otherwise, chosen under the institution kind
  /// it is treated as an organization, not a shop.
  static WorkspaceProfile forProfile(BusinessProfile profile, {List<WorkspaceModule>? customModules}) {
    if (profile.businessType == BusinessType.other && customModules != null && customModules.isNotEmpty) {
      return custom(customModules);
    }
    final base = profile.businessType == BusinessType.other && profile.workspaceKind == WorkspaceKind.institution
        ? organization
        : forType(profile.businessType);
    // An institution can switch its dashboard's parts on and off too.
    if (base.isInstitution && customModules != null && customModules.isNotEmpty) {
      return WorkspaceProfile(family: base.family, personKind: base.personKind, modules: customModules);
    }
    return base;
  }
}
