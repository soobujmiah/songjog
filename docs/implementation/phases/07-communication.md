# Phase 07 — Communication and connected experiences

**Status:** NOT_STARTED; planning document, not evidence of implementation or test success. Scope and dependencies follow [master plan](../MASTER_IMPLEMENTATION_PLAN.md) and [tracker](../PHASE_TRACKER.md).

## Objectives and scope
Provide authorized announcements, notifications and role-aware communication.

## Existing state
No production communication service is established in source reviewed. See [audit](../REPOSITORY_AUDIT.md) for source evidence.

## Requirements, dependencies and architecture decisions
Identity, tenant, relationships and relevant education/commerce workflows. Advanced analytics can consume non-sensitive delivery aggregates. See [architecture decisions](../ARCHITECTURE_DECISIONS.md); unresolved choices require review, not invented approvals.

## Implementation tasks and expected modules
Implement in-app notifications, recipient/consent checks, announcements and limited authorized conversations; provide email/SMS/push adapters.

Expected files or modules: Communication server module, Flutter notification center and domain event interfaces.

## Database and migration impact
Tenant-scoped messages, delivery preferences, recipient grants and audit/retention metadata.

## Security and privacy
Minimize sensitive payloads; prevent enumeration, enforce membership and explicit recipient authorization.

## Testing requirements
Cross-tenant recipient tests, revocation, consent, retry/idempotency and leakage checks.

## Acceptance criteria and completion evidence
Authorized recipients receive relevant notifications; unauthorized users cannot read content; integrations are labeled accurately. Evidence must include command, commit/artifact, outcome and limits, plus device verification where required. Compilation or a documented design alone does not meet acceptance.

### Measurable acceptance checks

- [ ] Send institution announcement and order update to eligible recipients; unauthorized tenants and removed members receive neither content nor accessible record.
- [ ] Test preference changes, revoked permission, duplicated delivery, empty/error states and sensitive-payload minimization; inactive adapters must not claim external delivery.

## Work performed, results and remaining work
No phase work, tests, device verification or acceptance recorded under this directive. All implementation tasks above remain.

## Known issues and next-phase dependencies
See [known issues](../KNOWN_ISSUES.md). Advanced analytics can consume non-sensitive delivery aggregates.
