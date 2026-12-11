# Database and data model — initial baseline

Status: initial documentation review completed; choices and implementation remain open. The current SQLite schema is documented in [repository audit](REPOSITORY_AUDIT.md); the following is a target model, not an existing migration or deployed service. See also `../DATA_MODEL.md` and `../PERSISTENCE_CONTRACT.md`.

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

## Logical entity and ownership contract

This is a design-level contract, not migration SQL. IDs below represent stable opaque identifiers, with creation/update metadata and revision where mutable. Tenant-local unique keys must include `organization_id`; cross-table relationships must validate the same tenant in both the application and database. Global identity fields must not store organization-private metadata.

| Entity | Ownership / essential references | Core constraints and visibility |
|---|---|---|
| User, verified contact, session | Global; contacts and sessions reference user | Unique verified contact policy and recovery must handle reassignment; never expose raw contact lookup. Sessions are revocable. |
| Organization, branch, department | Organization ID is tenant; branch/department reference organization | Composite tenant/reference validation; branch ownership cannot change silently. |
| Membership, role grant, assignment, invitation | Organization + user/resource; invitation has issuer, scope, expiry and redemption evidence | Multiple roles/memberships allowed; active state required; assigned resource must belong to same organization. |
| Relationship and identity link | Organization, local relationship ID, optional global user | Unique local ID; identity link is verified and revocable; organization-owned notes never flow to central profile. |
| Catalog item, stock movement | Organization, optional branch, item ID | Price/cost private; inventory updates are auditable movements with exact quantities. |
| Financial document, line, posting, payment, allocation, reversal | Organization; lines/payment allocations refer to original tenant-owned entities | Historical snapshots and currency fixed when posted; idempotency key uniqueness; corrections link originals and cannot exceed refundable/allocated amounts. |
| Academic session, class, subject, enrollment, attendance, assessment, result | Organization + assigned session/class/student/teacher | Only authorized assigned staff or own/guardian-scoped views; published results preserve revision/correction evidence. |
| Course, lesson, course enrollment, progress, certificate | Organization + course and authorized learner | Publication/access checks and protected assets; course enrollment separate from institutional enrollment. |
| Store, listing, cart, buyer order, seller order, fulfillment, refund, settlement | Listing/seller order belong to seller organization; buyer grouping belongs to buyer identity | Listing projection explicitly public; buyer sees only own order projection, seller sees own order projection. Financial links remain seller-scoped. |
| Notification, message, delivery preference, file metadata | Organization or explicit personal scope + permitted recipient/resource | Recipient and file access rechecked; payload minimizes sensitive text; attachment storage is private by default. |
| Entitlement, subscription, audit event, sync operation, outbox | Organization where applicable; actor and event references | Server decides commercial state; audit protects sensitive changes; operation idempotency scoped by actor/tenant and payload hash. |

## Migration phases and checkpoints

1. Produce a complete, versioned, verified local backup of profile, customers, products, transaction headers and lines before migration; existing export is incomplete and must not be mistaken for that backup. No destructive migration until a restore drill succeeds.
2. Add non-destructive dataset and provenance metadata, preserving v1/v2/v3 data, original IDs and REAL quantity values. Build migration fixtures from actual historical schema definitions rather than guessing what old data looked like.
3. Introduce exact representation alongside the legacy value. Convert only under a documented bounded rule; retain old value and recorded old computed amount. Flag disagreements for review; never recalculate and overwrite historical posted totals silently. Test both rollback and interrupted writes.
4. Explicitly authenticate and choose an organization to claim data. Detect duplicate local and remote entities, offer safe review and audit mapping; do not infer ownership from contact data. Upload idempotent batches with acknowledgement and restart checkpoints.
5. Keep unclaimed or rejected records available for local recovery/export. Restrict new sync use after tenant revocation and define the offline retention policy; never erase user records merely because entitlement expires.
