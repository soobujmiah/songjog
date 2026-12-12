# Phase 03 — Business and financial core

**Status:** NOT_STARTED; planning document, not evidence of implementation or test success. Scope and dependencies follow [master plan](../MASTER_IMPLEMENTATION_PLAN.md) and [tracker](../PHASE_TRACKER.md).

## Objectives and scope
Deliver dependable business workflows and exact auditable financial operations.

## Existing state
Manual local transactions exist, but REAL quantity, same-ID replacement, missing sale cost and inconsistent reporting are release risks. See [audit](../REPOSITORY_AUDIT.md) for source evidence.

## Requirements, dependencies and architecture decisions
Phase 0 and safe tenant/authorization boundaries before connected use. CRM links relationships; education fees and commerce orders consume finance. See [architecture decisions](../ARCHITECTURE_DECISIONS.md); unresolved choices require review, not invented approvals.

## Implementation tasks and expected modules
Design exact quantities and rounding; preserve legacy rows; enforce atomic/idempotent posting and reversals; implement products, customers, suppliers, sales, purchases, inventory, payments, expenses, receivables/payables and reports.

Expected files or modules: Domain/application financial services, SQLite migrations, repository, relevant screens and server finance modules.

## Database and migration impact
Versioned migration preserving original REAL values and snapshots; append-only posting and allocation tables.

## Security and privacy
Protect cost and financial reports; no silent overwrite; authorize postings and audit actor.

## Testing requirements
Boundary/property arithmetic, migration, concurrency, duplicate, partial payment, refund, reconciliation and privacy tests.

## Acceptance criteria and completion evidence
Business sale with partial payment and expense reconciles; exact totals and audit invariants pass; legacy data survives tested upgrade. Evidence must include command, commit/artifact, outcome and limits, plus device verification where required. Compilation or a documented design alone does not meet acceptance.

### Measurable acceptance checks

- [ ] Execute catalog → sale → partial payment → expense → report; reconcile posted prices, payment allocations, cash, receivable, gross profit and net result to independently calculated expected values.
- [ ] Run exact-arithmetic, fractional quantity, overflow, missing-cost and rounding fixtures across each supported currency/quantity rule; no double intermediate calculation.
- [ ] Migrate fixtures from every supported SQLite version; compare original and migrated records, simulate interruption and reject conflicting duplicate posting IDs; test linked reversal and refund.

## Work performed, results and remaining work
No phase work, tests, device verification or acceptance recorded under this directive. All implementation tasks above remain.

## Known issues and next-phase dependencies
See [known issues](../KNOWN_ISSUES.md). CRM links relationships; education fees and commerce orders consume finance.
