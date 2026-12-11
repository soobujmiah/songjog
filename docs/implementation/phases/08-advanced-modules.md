# Phase 08 — Advanced modules and analytics

**Status:** NOT_STARTED; planning document, not evidence of implementation or test success. Scope and dependencies follow [master plan](../MASTER_IMPLEMENTATION_PLAN.md) and [tracker](../PHASE_TRACKER.md).

## Objectives and scope
Add validated business capabilities and scoped operational analytics incrementally.

## Existing state
Existing category enum does not implement specialized workflows. See [audit](../REPOSITORY_AUDIT.md) for source evidence.

## Requirements, dependencies and architecture decisions
Reliable core, finance, privacy and validated domain requirements. Production operations and release need tested scaling characteristics. See [architecture decisions](../ARCHITECTURE_DECISIONS.md); unresolved choices require review, not invented approvals.

## Implementation tasks and expected modules
Prioritize branch/department workflows and reporting; define category-specific extensions by actual needs, avoid premature specializations.

Expected files or modules: Capability configuration, reporting queries, Flutter adaptive dashboards and selected domain modules.

## Database and migration impact
Tenant/branch scoped reporting projections; migrations only per approved feature.

## Security and privacy
Enforce underlying access in aggregates and prevent small-cohort disclosure.

## Testing requirements
Reconcile aggregates to source records; cross-tenant/branch tests; responsive dashboard and performance baselines.

## Acceptance criteria and completion evidence
Each added module has actual workflows, evidence and explicit entitlements; analytics reconcile and respect scope. Evidence must include command, commit/artifact, outcome and limits, plus device verification where required. Compilation or a documented design alone does not meet acceptance.

### Measurable acceptance checks

- [ ] For each selected specialization, define named user workflow, source-of-truth entities and acceptance fixture before implementation.
- [ ] Reconcile branch and organization aggregates to underlying financial records; verify branch-restricted users cannot infer unauthorized private records.

## Work performed, results and remaining work
No phase work, tests, device verification or acceptance recorded under this directive. All implementation tasks above remain.

## Known issues and next-phase dependencies
See [known issues](../KNOWN_ISSUES.md). Production operations and release need tested scaling characteristics.
