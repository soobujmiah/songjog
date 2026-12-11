# Phase 04 — Universal CRM and relationships

**Status:** NOT_STARTED; planning document, not evidence of implementation or test success. Scope and dependencies follow [master plan](../MASTER_IMPLEMENTATION_PLAN.md) and [tracker](../PHASE_TRACKER.md).

## Objectives and scope
Provide tenant-private counterparties with optional verified identity links.

## Existing state
Local customers exist; linking, consent and tenant scoping do not. See [audit](../REPOSITORY_AUDIT.md) for source evidence.

## Requirements, dependencies and architecture decisions
Identity/tenant, finance and privacy design. Education enrollment and marketplace interactions build on relationships. See [architecture decisions](../ARCHITECTURE_DECISIONS.md); unresolved choices require review, not invented approvals.

## Implementation tasks and expected modules
Implement relationship types, verified linking, search, archival, consent and organization-private notes; connect customer/supplier history without exposing other tenants.

Expected files or modules: Relationship domain, server authorization and Flutter customer/participant screens.

## Database and migration impact
Tenant-owned relationship and optional account-link tables; safe mapping of legacy customers.

## Security and privacy
No automatic identity matching or enumeration; guardian and patient records need restricted policies.

## Testing requirements
Same person in two organizations, unlinked contacts, revoked link, archival/history and unauthorized lookup tests.

## Acceptance criteria and completion evidence
Distinct org records stay private; consent-aware identity linking and history work with authorized access. Evidence must include command, commit/artifact, outcome and limits, plus device verification where required. Compilation or a documented design alone does not meet acceptance.

### Measurable acceptance checks

- [ ] Link one verified identity to two separate organizations; each sees only its own relationship fields and cannot enumerate the other.
- [ ] Exercise unlink, suspension and archival while preserving authorized financial history; verify customer/supplier and verified guardian scopes.

## Work performed, results and remaining work
No phase work, tests, device verification or acceptance recorded under this directive. All implementation tasks above remain.

## Known issues and next-phase dependencies
See [known issues](../KNOWN_ISSUES.md). Education enrollment and marketplace interactions build on relationships.
