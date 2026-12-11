# Phase 06 — Marketplace and commerce

**Status:** NOT_STARTED; planning document, not evidence of implementation or test success. Scope and dependencies follow [master plan](../MASTER_IMPLEMENTATION_PLAN.md) and [tracker](../PHASE_TRACKER.md).

## Objectives and scope
Connect seller stores and buyer orders without disclosing private business records.

## Existing state
No marketplace or verified provider integration is established. See [audit](../REPOSITORY_AUDIT.md) for source evidence.

## Requirements, dependencies and architecture decisions
Identity, tenant, finance, CRM, inventory and secure files. Communication and analytics consume scoped order events. See [architecture decisions](../ARCHITECTURE_DECISIONS.md); unresolved choices require review, not invented approvals.

## Implementation tasks and expected modules
Build seller verification, public store/listing projections, search, cart, checkout, order states, fulfillment, reviews, returns/refunds and settlement foundations.

Expected files or modules: Commerce domain/server APIs, seller/buyer Flutter flows, private storage and provider adapters.

## Database and migration impact
Seller-scoped listings/orders, immutable snapshots, reservations, refunds and separate settlement records.

## Security and privacy
No private costs/reports in public projections; verify payment callbacks and authorize buyer/seller order access.

## Testing requirements
Cross-seller leakage, mixed carts, inventory races, retries, refund and reconciliation tests.

## Acceptance criteria and completion evidence
Buyer discovers and orders from seller under authorized contexts; seller records match; no payment marked successful without verified provider evidence. Evidence must include command, commit/artifact, outcome and limits, plus device verification where required. Compilation or a documented design alone does not meet acceptance.

### Measurable acceptance checks

- [ ] Publish a seller listing, browse as a different buyer, submit an order and verify seller-specific order snapshots and stock behavior.
- [ ] Attempt cross-seller access to private cost, customer and order records; all unauthorized reads and mutations fail.
- [ ] Exercise duplicate callback, partial refund, cancellation and settlement reconciliation; no real payment success without authenticated provider confirmation.

## Work performed, results and remaining work
No phase work, tests, device verification or acceptance recorded under this directive. All implementation tasks above remain.

## Known issues and next-phase dependencies
See [known issues](../KNOWN_ISSUES.md). Communication and analytics consume scoped order events.
