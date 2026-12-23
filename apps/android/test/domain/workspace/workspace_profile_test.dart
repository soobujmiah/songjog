import 'package:flutter_test/flutter_test.dart';
import 'package:songjog/application/onboarding/workspace_categories.dart';
import 'package:songjog/domain/models/business_profile.dart';
import 'package:songjog/domain/workspace/workspace_profile.dart';

BusinessProfile _profile(WorkspaceKind kind, BusinessType type) => BusinessProfile(
      id: 'p',
      name: 'n',
      workspaceKind: kind,
      businessType: type,
    );

void main() {
  test('every organization type resolves to a dashboard family', () {
    for (final type in BusinessType.values) {
      final profile = WorkspaceProfileRegistry.forType(type);
      expect(profile.modules, isNotEmpty, reason: type.name);
      expect(profile.isInstitution, profile.personKind != null);
    }
  });

  test('shops get the sales dashboard, schools never do', () {
    expect(WorkspaceProfileRegistry.forType(BusinessType.retail).family, DashboardFamily.commerce);
    expect(WorkspaceProfileRegistry.forType(BusinessType.pharmacy).family, DashboardFamily.commerce);
    expect(WorkspaceProfileRegistry.forType(BusinessType.computerMobileService).family, DashboardFamily.service);
    for (final type in [BusinessType.school, BusinessType.college, BusinessType.coaching, BusinessType.trainingCenter]) {
      final profile = WorkspaceProfileRegistry.forType(type);
      expect(profile.family, DashboardFamily.education, reason: type.name);
      expect(profile.personKind, PersonKind.student);
      expect(profile.has(WorkspaceModule.attendance), isTrue);
      expect(profile.has(WorkspaceModule.sales), isFalse);
      for (final module in [WorkspaceModule.notices, WorkspaceModule.routine, WorkspaceModule.exams, WorkspaceModule.certificates]) {
        expect(profile.has(module), isTrue, reason: '${type.name} ${module.name}');
      }
    }
  });

  test('healthcare gets patients and appointments, organizations get members', () {
    final health = WorkspaceProfileRegistry.forType(BusinessType.healthcareInstitution);
    expect(health.personKind, PersonKind.patient);
    expect(health.has(WorkspaceModule.appointments), isTrue);
    expect(health.has(WorkspaceModule.attendance), isFalse);
    expect(health.has(WorkspaceModule.exams), isFalse);
    expect(health.has(WorkspaceModule.prescriptions), isTrue);
    expect(health.has(WorkspaceModule.medicineStore), isTrue);
    for (final type in [BusinessType.nonprofit, BusinessType.association]) {
      expect(WorkspaceProfileRegistry.forType(type).personKind, PersonKind.member);
    }
  });

  test('"other" follows the chosen workspace kind', () {
    expect(
      WorkspaceProfileRegistry.forProfile(_profile(WorkspaceKind.institution, BusinessType.other)).family,
      DashboardFamily.organization,
    );
    expect(
      WorkspaceProfileRegistry.forProfile(_profile(WorkspaceKind.business, BusinessType.other)).family,
      DashboardFamily.commerce,
    );
  });

  test('"other" with picked modules gets exactly those, in a fixed order', () {
    final custom = WorkspaceProfileRegistry.forProfile(
      _profile(WorkspaceKind.business, BusinessType.other),
      customModules: const [WorkspaceModule.notices, WorkspaceModule.sales, WorkspaceModule.serviceSales],
    );
    expect(custom.family, DashboardFamily.custom);
    expect(custom.isInstitution, isTrue);
    expect(custom.modules, [WorkspaceModule.sales, WorkspaceModule.notices]);
    // A school keeps its own kind of dashboard, with the parts its owner picked.
    final school = WorkspaceProfileRegistry.forProfile(
      _profile(WorkspaceKind.institution, BusinessType.school),
      customModules: const [WorkspaceModule.people, WorkspaceModule.exams],
    );
    expect(school.family, DashboardFamily.education);
    expect(school.modules, [WorkspaceModule.people, WorkspaceModule.exams]);
    expect(WorkspaceProfileRegistry.suggestedFor(WorkspaceKind.business), contains(WorkspaceModule.sales));
  });

  test('every institution category offered at onboarding opens an institution dashboard', () {
    for (final type in WorkspaceCategories.institution) {
      final profile = WorkspaceProfileRegistry.forProfile(_profile(WorkspaceKind.institution, type));
      expect(profile.isInstitution, isTrue, reason: type.name);
    }
  });

  test('a course academy puts the learning centre and paid courses first', () {
    final p = WorkspaceProfileRegistry.forType(BusinessType.courseAcademy);
    expect(p.modules.first, WorkspaceModule.onlineCourses);
    expect(p.has(WorkspaceModule.programs), isTrue);
    expect(p.personKind, PersonKind.student);
    expect(WorkspaceCategories.institution, contains(BusinessType.courseAcademy));
    expect(WorkspaceCategories.business, contains(BusinessType.personal));
  });
}
