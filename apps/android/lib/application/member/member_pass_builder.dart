import '../../app/app_services.dart';
import '../../domain/models/academic_records.dart';
import '../../domain/models/institution_records.dart';
import '../../domain/models/member_pass.dart';
import '../../domain/workspace/workspace_profile.dart';

/// Gathers what an organization shares with one person into a [MemberPass].
Future<MemberPass?> buildMemberPass(AppServices services, String personId, {DateTime? now}) async {
  final profile = await services.repository.getProfile();
  final person = await services.institution.getPerson(personId);
  if (profile == null || person == null) return null;
  final kind = WorkspaceProfileRegistry.forProfile(profile).personKind ?? PersonKind.member;
  final groups = await services.institution.getGroups();
  final group = groups.where((g) => g.id == person.groupId).firstOrNull;
  final ledger = await services.institution.getLedger(personId);

  final results = <PassResult>[];
  final routine = <PassPeriod>[];
  final notices = <PassNotice>[];
  if (kind == PersonKind.student) {
    final scale = await services.gradingScale();
    for (final exam in await services.academic.getExams()) {
      if (exam.groupId != null && exam.groupId != person.groupId) continue;
      final marks = (await services.academic.getMarks(exam.id))[personId];
      if (marks == null || marks.isEmpty) continue;
      results.add(PassResult(exam: exam.name, heldOn: exam.heldOn, subjects: [
        for (final s in exam.subjects)
          (s.name, marks[s.name], s.fullMarks, marks[s.name] == null ? 'F' : gradeFor(marks[s.name]!, s.fullMarks, passMarks: s.passMarks, scale: scale).letter),
      ]));
    }
    if (person.groupId != null) {
      for (final s in await services.academic.getRoutine(person.groupId!)) {
        routine.add(PassPeriod(weekday: s.weekday, startMinute: s.startMinute, endMinute: s.endMinute, subject: s.subject, teacher: s.teacher));
      }
    }
  }
  final holidays = (await services.holidays()).items;
  for (final n in await services.academic.getNotices(groupId: person.groupId)) {
    final off = holidays.where((h) => h.noticeId == n.id).firstOrNull;
    notices.add(PassNotice(title: n.title, body: n.body, at: n.publishedAt, offFrom: off?.from, offTo: off?.to));
  }
  for (final h in holidays.where((h) => h.noticeId == null)) {
    notices.add(PassNotice(title: h.title, body: '', at: h.from, offFrom: h.from, offTo: h.to));
  }
  final appointments = kind == PersonKind.patient
      ? [
          for (final a in await services.institution.getAppointments())
            if (a.personId == personId && a.status == AppointmentStatus.scheduled) a.scheduledAt,
        ]
      : <DateTime>[];

  return MemberPass(
    orgId: profile.id,
    orgName: profile.name,
    orgType: profile.businessType.name,
    orgPhone: profile.phone,
    orgAddress: profile.address,
    personId: person.id,
    personName: person.name,
    personKind: kind.name,
    identifier: person.identifier,
    groupName: group?.name,
    issuedAt: now ?? DateTime.now(),
    charges: [for (final c in ledger.charges) PassMoney(purpose: c.purpose, amountMinor: c.amountMinor, at: c.createdAt, dueAt: c.dueAt)],
    payments: [
      for (final c in ledger.collections)
        PassMoney(purpose: c.purpose, amountMinor: c.amountMinor, at: c.createdAt, method: c.method.name, receiptNo: c.id),
    ],
    results: results,
    routine: routine,
    notices: notices,
    appointments: appointments,
  );
}
