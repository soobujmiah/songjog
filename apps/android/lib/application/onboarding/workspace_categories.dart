import '../../domain/models/business_profile.dart';

/// Selection options only. These categories do not enable industry-specific
/// modules or assert that a connected account or organization exists.
class WorkspaceCategories {
  static const business = <BusinessType>[
    BusinessType.generalShop, BusinessType.retail, BusinessType.wholesale,
    BusinessType.service, BusinessType.professionalService,
    BusinessType.computerMobileService, BusinessType.printingDigital,
    BusinessType.mfsRecharge, BusinessType.restaurant, BusinessType.pharmacy,
    BusinessType.onlineBusiness, BusinessType.manufacturing,
    BusinessType.agriculture, BusinessType.other, BusinessType.personal,
  ];
  static const institution = <BusinessType>[
    BusinessType.institution, BusinessType.school, BusinessType.college,
    BusinessType.institute, BusinessType.coaching, BusinessType.trainingCenter,
    BusinessType.courseAcademy,
    BusinessType.nonprofit, BusinessType.association,
    BusinessType.healthcareInstitution, BusinessType.other,
  ];

  static List<BusinessType> forKind(WorkspaceKind kind) =>
      kind == WorkspaceKind.business ? business : institution;
}
