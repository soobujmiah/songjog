# Database and data model — draft

Status: IN_PROGRESS. The current SQLite schema is documented in [repository audit](REPOSITORY_AUDIT.md); the following is a target model, not an existing migration or deployed service. See also `../DATA_MODEL.md` and `../PERSISTENCE_CONTRACT.md`.

## Entity boundaries

- Central `User` holds identity and verified contacts; a session belongs to a user. Separate `Organization`, `Branch`, `Department`, `Membership` and role/permission/assignment grants scope organizational access. Multiple memberships are allowed; membership status is authoritative server state. Do not place org-private fields on the central user profile.
- Each private operational entity has an organization identifier and stable ID; any branch/department belongs to that same organization. References between tenant-owned records must include/check organization scope, including line items, attachments and background jobs. An ID supplied by a client never grants access.
- A tenant-owned `Relationship` represents a customer, supplier, student, employee or guardian relationship; an optional user link is established by a verified, authorized workflow. Different tenants have different relationship records even if linked to the same identity. Guardian access additionally requires a verified relationship, allowed scope and lifecycle controls.
- Education resources include session, class, subject, assignment, enrollment, attendance, assessment, result, fee obligation and payment allocation; LMS adds course, lesson, course enrollment and progress. Marketplace separates public store/listing projections from private seller data, orders, order lines, fulfillment, payments/refunds and settlement. Communication stores authorized recipients and minimizes sensitive notification content.
- Transaction and line snapshots preserve currency, integer price/cost and exact quantity; payment/allocation, inventory movement, reversal and financial posting have stable links. Append-only posted evidence and correction records replace silent overwrite. An explicit accounting model and legal/tax requirements require further design, not an invented completed ledger.

## Local evolution and migration safety

SQLite v3 has one effective profile, customers, products, transaction headers and lines; no central identities or tenant IDs. Never assign pre-existing data to an online account merely by matching a phone number. Require an explicit, authenticated import/claim flow and conflict review. Define a durable local dataset ID and mapping before any sync; retain original records, snapshots, versions and recovery evidence. Design schema migrations from every supported version, test upgrade, interruption, rollback/recovery and export, and avoid destructive reinterpretation of historical quantity or monetary data. `REAL` quantities may have already lost their original entered decimal; the exact conversion policy must account for ambiguity, retain originals and flag exceptions rather than silently rewriting history.

A production server database, access policy implementation and replication protocol are undecided. Database constraints, tenant-scoped indexes, explicit foreign keys, application authorization and test coverage are complementary; none alone proves isolation. Store protected files under tenant-aware authorization rather than public predictable paths. Define retention, deletion, backups, restore, encryption and data export with the privacy plan.

## Required tests and open decisions

Fixtures for schema v1/v2/v3 through newest, multi-tenant foreign references, same-ID retry versus conflicting payload, power-loss/transaction failure, bounded decimal quantities and rounding, legacy ambiguity, reversible corrections, snapshot preservation, export/restore and backup recovery. Decide precision/scale, rounding, currency support, canonical event/posting model, IDs and conflict policy before implementation. No migration or production database has been implemented by this document.

## Existing migration inventory and design guardrails

| SQLite version | Current source upgrade path | Open evidence |
|---|---|---|
| 1 | Add `currency_code` default BDT and transaction customer index, then run v3 branch | Construct a genuine v1 fixture and test full v1→current migration; no such test found. |
| 2 | Create customer and product tables | Test real v2 fixtures including private prices and multi-line transactions. |
| 3 | Current create schema includes profile, transaction, transaction_lines, customers, products | Test reopen, failure injection, same-ID behavior and all supported future migrations. |

Current app saves header and lines in one SQLite transaction; it uses replacement, so atomicity does not imply immutability. `customer_id` is not declared as a customer foreign key. Store line values and original legacy quantity as evidence during any future migration, without assuming that a decimal string can be reconstructed from a REAL. A backup must be verified as restorable before any destructive migration; retain unchanged original data and report any disputed record rather than quietly altering a posted total.
