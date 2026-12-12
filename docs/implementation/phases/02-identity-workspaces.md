# Phase 02 — Identity and workspace architecture

**Status:** NOT_STARTED; planning document, not evidence of implementation or test success. Scope and dependencies follow [master plan](../MASTER_IMPLEMENTATION_PLAN.md) and [tracker](../PHASE_TRACKER.md).

## Objectives and scope
Provide central identity and authorized organizations, roles, membership and switching.

## Existing state
Local single-profile onboarding exists; login is disabled and no trusted identity is established. See [audit](../REPOSITORY_AUDIT.md) for source evidence.

## Requirements, dependencies and architecture decisions
Phase 0, design foundation; minimal trusted server and authorization precede connected release. Finance, CRM, education and commerce need trusted context. See [architecture decisions](../ARCHITECTURE_DECISIONS.md); unresolved choices require review, not invented approvals.

## Implementation tasks and expected modules
Specify identity contracts; implement secure sessions, account recovery, org creation, memberships and scoped roles; invitations, approvals, suspension and workspace switching.

Expected files or modules: Flutter application/data/presentation layers; new modular server identity and organization modules; authorization tests.

## Database and migration impact
Introduce user, organization, membership, invitation and audit schemas with safe local import mapping.

## Security and privacy
Deny by default, generic enumeration-resistant responses, verified contact, expiring one-use invitations and server-side checks.

## Testing requirements
Cross-org and multi-role negative matrix, replay, session expiry/recovery, last owner and revoked membership tests.

## Acceptance criteria and completion evidence
A single account accesses only authorized memberships; revocation and invitation rules enforce server-side; realistic multi-role test passes. Evidence must include command, commit/artifact, outcome and limits, plus device verification where required. Compilation or a documented design alone does not meet acceptance.

### Measurable acceptance checks

- [ ] One authenticated test user owns tenant A and teaches and studies in tenants B/C; switch between contexts without creating another account.
- [ ] For every protected membership operation test valid authorization, missing grant, wrong tenant, revoked membership and expired session; deny all negatives.
- [ ] Exercise invitation expiry/replay, approval, suspension, last-owner protection and account recovery; test actor and tenant audit fields.

## Work performed, results and remaining work
No phase work, tests, device verification or acceptance recorded under this directive. All implementation tasks above remain.

## Known issues and next-phase dependencies
See [known issues](../KNOWN_ISSUES.md). Finance, CRM, education and commerce need trusted context.
