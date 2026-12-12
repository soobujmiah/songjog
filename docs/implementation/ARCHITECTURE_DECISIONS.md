# Architecture decisions and open questions — initial baseline

This index links the repository's decision records: [0001 trusted tenancy](../adr/0001-trusted-multitenant-boundary.md), [0002 financial integrity](../adr/0002-financial-integrity-boundary.md), and [0003 local-first sync](../adr/0003-local-first-sync.md). These accept design constraints from the directive, not claims that the systems are implemented. Specific unresolved decisions and alternatives remain below.

| Topic | Working direction / rationale | Trade-off / unresolved |
|---|---|---|
| Deployment | Modular monolith before microservices: coherent transactions and lower operational overhead. | Technology, hosting, scaling and ownership undecided. |
| Identity and tenancy | Central user separate from tenant memberships; server authorization per resource. | Offline caches cannot guarantee immediate revocation; policy needed. |
| Phase order | Deliver minimal trusted backend before connected multi-user phases 2–8, complete broad synchronization/commercial phase 9 later. | Adds backend work earlier than numbered roadmap but avoids insecure client-only claims. |
| Financial representation | Integer minor currency plus exact scaled quantities; immutable posted records and linked corrections. | Precision, rounding, posting model and legacy REAL conversion require explicit analysis. |
| Private relationships | Tenant-owned records optionally linked to verified central identity. | More explicit relationship management but avoids accidental cross-org disclosure. |
| Public commerce | Curated public projection separate from internal business data. | Projection consistency and moderation must be managed. |
| Local-first | Preserve supported SQLite data and use durable, authenticated idempotent outbox for approved workflows. | Recovery, revocation, conflicts and encryption need owner/security decisions. |

Open owner decisions: identity/recovery channels, hosting and data jurisdiction, paid providers/settlement and marketplace legal role, child/guardian consent, retention and deletion requirements, offline grace after membership/entitlement revocation, release sequencing and production recovery objectives. Record alternatives, implications and decisions without inventing approval. Decisions that require owner or specialist input remain open and must be resolved before the affected work or production operation.

## Alternatives requiring a decision before implementation

### Exact quantities and historical migration

- **Scaled integers:** store quantity numerator at a documented fixed scale, multiply using checked integer arithmetic and round at a documented line/posting boundary. Easy SQLite indexing and deterministic cross-language behavior; a fixed scale restricts precision and intermediate multiplication needs overflow checks.
- **Canonical decimal text/coefficient plus scale:** preserve entered decimal precision, with exact decimal arithmetic in all runtimes. More flexible but requires a carefully shared arithmetic contract, ordering/indexing strategy and bounds.
- **Legacy REAL preservation:** keep source values and conversion metadata, classify ambiguous conversions and provide review/export instead of silently rewriting. Cannot reconstruct the originally entered digits in all cases. Both exact options require a round-trip, legacy comparison and recovery strategy. Product precision and rounding requirements are unresolved; this record does not approve destructive conversion.

### Server tenant isolation

- **Shared database and tenant-key constraints/row policies:** lower operating overhead, with strict per-query enforcement and cross-tenant negative tests essential.
- **Separate databases per tenant:** stronger physical separation and per-tenant restore boundaries, but greater operational cost and migration complexity.
- **Hybrid:** isolate sensitive or large tenants when operationally justified, at the cost of routing and deployment complexity. Start with a design that can enforce tenant ownership without assuming a specific provider; select deployment only after cost, scale and data-residency requirements are known.

### Identity and recovery

Phone OTP, email credentials, external identity providers and passkeys have different recovery, delivery-cost, accessibility and enumeration risks. A provider must support verified contact, safe session lifecycle and revocation, with a recovery plan that does not transfer organizations based on unverified phone ownership. `../SECURITY.md` states a phone-first preference, not approval to procure an SMS service. Owner choice is needed for provider and spending.

### Offline membership and entitlements

- Disable protected offline access immediately on loss of connectivity: stronger revocation but harms legitimate local-first use.
- Cache signed, expiring scoped grants with explicit grace: useful offline but revocation cannot take effect until reconnect/expiry and shared-device data remains exposed.
- Permit selected non-sensitive workflows only, queue writes and reauthorize at sync: narrower risk, but still requires clear rejected-work and data recovery behavior. Decide allowed actions, maximum grace, local encryption and recovery with owner and security review; never claim immediate revocation offline.

### Finance posting model

A structured single-entry journal is simpler for an early bookkeeping slice but may not independently reconcile balances and liabilities. A double-entry ledger adds balancing constraints and traceability for receivables, seller liabilities and settlement, but increases design and migration complexity. Determine intended accounting semantics and legal obligations before choosing. Either option must use exact arithmetic, immutable posted records, linked reversals, auditable allocations and tests; never represent estimated profit as known profit.

## Decision ledger and blocked scope

| Decision needed | Alternatives and consequence | Safe work while unresolved |
|---|---|---|
| Hosting, jurisdiction and recovery objectives | Local managed hosting reduces operations but may constrain residency; self-hosting offers control but increases operations. Owner must approve recurring cost and residency. | Build provider-neutral contracts and isolated automated tests; no production deployment or data upload. |
| Identity and recovery provider | Phone OTP has delivery cost and number-reassignment risk; email or federated providers have different accessibility/recovery trade-offs. | Build provider-neutral identity interface, authorization contracts and test doubles that cannot be shipped as fake production auth. |
| Payment provider and legal settlement role | Direct provider integration requires approval, webhook security, compliance and possible custody obligations; manual recording is not online payment. | Build explicit payment-attempt/refund state model and verified-callback interface; never mark a real charge settled. |
| Child consent and retention | Jurisdiction/institution rules differ; excessive retention is a privacy risk, premature deletion can violate legal duties. | Design field-level minimization and tenant tests using synthetic data; do not collect real child or patient records in production. |
| Offline and subscription grace | Short grace limits exposure but reduces usability; long grace increases revocation risk. | Isolate pending work, display offline state and keep export available; do not silently assume authorized access after revocation. |
| Exact quantity and posting model | Fixed-scale and variable-scale options have precision/complexity trade-offs; single-entry versus double-entry affects reconciliation. | Preserve existing values; implement only isolated, tested calculations after selecting a documented technical contract; no destructive financial migration. |
| First release scope and visual approval | Owner-first and full ecosystem can be phased without making private workflows public before their foundations. | Implement dependency-safe local/security slices; make no release promise until owner scope and release gates are satisfied. |
