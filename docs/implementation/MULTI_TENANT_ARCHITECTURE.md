# Multi-tenant architecture — initial baseline

Existing SQLite operations are not tenant scoped; no isolation is claimed. Target: organizations are the tenant boundary, with users connected by active memberships. Branches and departments are scoped subdivisions, not automatic cross-tenant grants. See [identity](IDENTITY_AND_ACCESS_CONTROL.md) and [data model](DATABASE_AND_DATA_MODEL.md).

## Enforced boundaries

Every protected command resolves authenticated principal, organization, membership state, action and resource scope from trusted server state; a client-supplied organization ID selects context but cannot grant it. Tenant-owned tables and foreign references carry tenant IDs and enforce same-tenant relationships via constraints and repository queries. Global identities and explicit public listing projections are separate from tenant-private content. Cross-tenant links require explicit grants and audit; buyer orders disclose only necessary seller and buyer fields. Secure all read and write paths: search indexes, reports, exports, cache keys, asynchronous jobs, object storage, notifications and analytics. Test direct object reference attacks as well as list endpoints. Database row-level security may add defense in depth but is not a substitute for authorization; technology remains undecided.

Membership suspension stops new authorized requests; service jobs recheck or use a narrowly scoped, audited delegation. Cached data cannot be reliably remotely recalled while offline, so choose retention, encryption, expiry and offline grace after threat analysis. Invitations and verified guardian relationships never imply access to unrelated records. Avoid automatic cross-org matching or public enumeration of private users.

## Evidence and open design

Negative test matrix: two tenants with overlapping local IDs; each role on list, read, update, delete, reports, search, files, job replay and notifications; cross-tenant references; revoked membership and stale caches; authorized sharing and withdrawal. Decide tenancy database isolation model, enforcement stack, operational support access and regional storage after security and cost review. No backend or verification exists yet.

## Cross-boundary data paths and negative acceptance

| Path | Required tenant/permission guard | Negative verification |
|---|---|---|
| REST/API mutation | Resolve actor, org, active grant, resource ownership and any scoped assignment within same trusted transaction | Tenant A changes org ID or resource ID to B: no mutation and no private existence disclosure. |
| Transaction references | Validate all parent/child IDs share tenant except documented authorized links | Posting with customer, product or branch from another tenant is rejected atomically. |
| Reports and search | Index/query scoped at retrieval time and every returned field authorized | Search and aggregated report with B's identifiers do not return B's content or counts. |
| Files and exports | Check tenant, resource and action before issuing short-lived delivery or download | Guessed file IDs and expired/revoked access cannot download other tenant data. |
| Jobs and notifications | Carry tenant and narrow delegation, revalidate relevant membership/grants, minimize payload | A queued job after suspension cannot leak record details or act in B. |
| Public marketplace | Public projection explicitly published, no join to private costs, notes or customer data | Competing sellers and anonymous callers cannot retrieve cost, tenant contacts or internal reports. |
| Sync and cache | Server reauthorizes each operation; cache keys and local datasets identify account and tenant | Switching accounts/tenants or replaying stale work cannot expose or submit another tenant's records. |

These controls require implementation and adversarial tests on every supported backend path. Specify timing/error uniformity and rate limiting where resource existence is sensitive; a generic HTTP response by itself is not sufficient to prevent enumeration.
