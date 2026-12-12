# Phase 09 — Backend synchronization and commercial infrastructure

**Status:** NOT_STARTED; planning document, not evidence of implementation or test success. Scope and dependencies follow [master plan](../MASTER_IMPLEMENTATION_PLAN.md) and [tracker](../PHASE_TRACKER.md).

## Objectives and scope
Complete production backend, reliable synchronization, recovery and server-authoritative commercial controls.

## Existing state
Current app is local only; no sync or paid entitlement verified. See [audit](../REPOSITORY_AUDIT.md) for source evidence.

## Requirements, dependencies and architecture decisions
Minimal backend is prerequisite for phases 2–8; this phase completes its broader capabilities. Final release needs operational and security gate evidence. See [architecture decisions](../ARCHITECTURE_DECISIONS.md); unresolved choices require review, not invented approvals.

## Implementation tasks and expected modules
Implement versioned sync outbox, conflict UI, backup/restore, operations, plan/trial/seat entitlement and provider-neutral integrations.

Expected files or modules: Backend modular services, Flutter synchronization/data layer, CI/operations configuration and provider adapters.

## Database and migration impact
Stable operation IDs, tenant scoped server schema, replication cursor, entitlement and audited billing records.

## Security and privacy
Server reauthorization, signed/provider-verified callbacks, secret management, revocation and explicit offline grace.

## Testing requirements
Network failure, replay, multi-device conflict, cross-tenant isolation, restore drills, entitlement expiry and provider verification tests.

## Acceptance criteria and completion evidence
Sync retries cannot duplicate finance; restore recovers tested dataset; server denies revoked/unauthorized access and entitlements; real integrations evidenced. Evidence must include command, commit/artifact, outcome and limits, plus device verification where required. Compilation or a documented design alone does not meet acceptance.

### Measurable acceptance checks

- [ ] Sync the same financial operation through disconnect, retry and duplicate delivery; server creates exactly one authorized posting or rejects with recoverable conflict.
- [ ] Restore a verified backup into an isolated environment and reconcile expected counts, financial totals and tenant ownership; test revoked sessions and offline expiry.
- [ ] Verify trial expiration, renewal, seat/module limits and server entitlement denial without deleting data; test provider callbacks only with approved integration.

## Work performed, results and remaining work
No phase work, tests, device verification or acceptance recorded under this directive. All implementation tasks above remain.

## Known issues and next-phase dependencies
See [known issues](../KNOWN_ISSUES.md). Final release needs operational and security gate evidence.
