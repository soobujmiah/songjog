# Phase 10 — Quality, security and release preparation

**Status:** NOT_STARTED; planning document, not evidence of implementation or test success. Scope and dependencies follow [master plan](../MASTER_IMPLEMENTATION_PLAN.md) and [tracker](../PHASE_TRACKER.md).

## Objectives and scope
Validate release readiness through current evidence rather than feature counts.

## Existing state
No current device or release artifact verification; debug signing and critical native intent path block release. See [audit](../REPOSITORY_AUDIT.md) for source evidence.

## Requirements, dependencies and architecture decisions
All release-scope implementation, documentation and approved production configuration. Only then consider an approved staged production release. See [architecture decisions](../ARCHITECTURE_DECISIONS.md); unresolved choices require review, not invented approvals.

## Implementation tasks and expected modules
Run functional, financial, security, migration, localization, accessibility, offline and Android CI/device gates; perform threat review, restore drill, release checklist and owner go/no-go.

Expected files or modules: Test suites, CI workflows, security/release runbooks and authorized release configuration.

## Database and migration impact
Verify full migration chain and restore; no unreviewed production data change.

## Security and privacy
Close exported native test-intent path; verify signing, secrets, tenant isolation and incident readiness.

## Testing requirements
Run full applicable suites and release-variant explicit-intent/device tests; record exact builds, artifacts and results.

## Acceptance criteria and completion evidence
Every required gate passes with evidence and owner approval; remaining risks are explicitly accepted or release remains blocked. Evidence must include command, commit/artifact, outcome and limits, plus device verification where required. Compilation or a documented design alone does not meet acceptance.

### Measurable acceptance checks

- [ ] Record current commit, CI run, artifact hash and result for format, analysis, relevant unit/widget/integration/migration/security checks; release-variant tests cover exported seed intents and debug channel.
- [ ] Complete localization, accessibility, privacy, financial reconciliation, tenant isolation, recovery and supported device matrix; no historical-only result counts for current artifact.
- [ ] Verify release signing, secrets, monitoring, rollback and restore; obtain explicit owner approval before production deployment.

## Work performed, results and remaining work
No phase work, tests, device verification or acceptance recorded under this directive. All implementation tasks above remain.

## Known issues and next-phase dependencies
See [known issues](../KNOWN_ISSUES.md). Only then consider an approved staged production release.
