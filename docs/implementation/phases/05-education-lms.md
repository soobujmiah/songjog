# Phase 05 — Education and LMS

**Status:** NOT_STARTED; planning document, not evidence of implementation or test success. Scope and dependencies follow [master plan](../MASTER_IMPLEMENTATION_PLAN.md) and [tracker](../PHASE_TRACKER.md).

## Objectives and scope
Implement academic operations and optional online learning using common identity and finance.

## Existing state
Institution profile category exists; no complete academic or LMS workflow verified. See [audit](../REPOSITORY_AUDIT.md) for source evidence.

## Requirements, dependencies and architecture decisions
Identity, tenant, assignments, CRM and financial foundations. Communication supports academic notices; analytics uses authorized aggregates. See [architecture decisions](../ARCHITECTURE_DECISIONS.md); unresolved choices require review, not invented approvals.

## Implementation tasks and expected modules
Implement sessions/classes/subjects, admissions, enrollment, staff assignments, attendance, exams/results, fee flows, guardian access, course/lesson publication, quizzes, progress and certificates.

Expected files or modules: Education and LMS domain/server modules, Flutter role dashboards and protected files.

## Database and migration impact
Tenant-scoped academic and course records, audit, fee obligations and financial links.

## Security and privacy
Student-specific/guardian scope, staff assignments, protected documents and consent/retention rules.

## Testing requirements
School enrolls student, assigns teacher, records attendance/result and fees; LMS progress and unauthorized guardian/teacher tests.

## Acceptance criteria and completion evidence
Academic and course workflows work independently or together, fees reconcile and access-negative tests pass. Evidence must include command, commit/artifact, outcome and limits, plus device verification where required. Compilation or a documented design alone does not meet acceptance.

### Measurable acceptance checks

- [ ] Create school/session/class, invite and assign teacher, enroll student, record attendance, publish a result and allocate tuition payment; assert tenant-scoped records and finance reconciliation.
- [ ] Prove unassigned teachers, unrelated students and unverified guardians cannot read or change records, including documents and notifications.
- [ ] Publish an LMS course, enroll learner, complete lesson/assessment and verify progress and certificate; distinguish free and verified-paid access.

## Work performed, results and remaining work
No phase work, tests, device verification or acceptance recorded under this directive. All implementation tasks above remain.

## Known issues and next-phase dependencies
See [known issues](../KNOWN_ISSUES.md). Communication supports academic notices; analytics uses authorized aggregates.
