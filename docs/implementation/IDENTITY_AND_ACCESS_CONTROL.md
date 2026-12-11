# Identity and access control — initial baseline

Status: initial documentation review completed; a target security contract, not a claim of existing authentication. The current app loads a local owner profile; no trusted identity or membership enforcement was established in the reviewed code.

## Access model

A person signs in once to a central account. An organization is a separate resource; memberships bind users to organizations with status, scoped roles, and optional branch, department, class or resource assignments. One account may own, teach, study and buy concurrently. Effective authority depends on authenticated subject, active membership, action, resource, organization, assignment, entitlement and context; selecting a role/workspace changes presentation only. Prefer deny-by-default, least privilege and explicit grants; decide ownership transfer and last-owner protection before implementation.

The server verifies identity, active membership and resource-to-tenant ownership for each protected request and each asynchronous job, search, report and file read. Cross-tenant sharing must be explicit, revocable, purpose-limited and audited; public listings are deliberate projections, not broad tenant access. Service credentials are scoped and never embedded in clients. Revocation and session expiration must be checked server-side; cached/offline access needs a threat model and an explicit bounded policy, not a claim of instantaneous revocation offline.

## Membership lifecycle

Create invitation scoped to organization and intended role, with expiry, single-use/controlled redemption, rate limits and verification. A registration code is not authorization to read data. Acceptance links a verified account, with administrator approval when required; audit issuance, acceptance, changes, suspension and removal. Prevent enumeration with generic responses and throttling. Guardians need verified relationship and student-specific authorization. Staff access requires assignments; a membership alone does not grant all student or financial records.

## Verification and unresolved choices

Test multi-role/multi-org switching, every action with missing, revoked, cross-tenant and insufficient permissions, guessed identifiers, invitation replay, last-owner removal, session recovery and expiry, file/search/report paths and audit events. Identity provider, recovery methods, identity proofing, organization ownership disputes, token lifecycle, offline revocation behavior and child-consent rules remain unresolved; select only after risk and owner review. No sensitive feature should depend on local UI role selection as a security boundary.

## Initial action-by-resource policy matrix

This is a minimum target for server tests, not a complete permission catalog or an implementation. Every row additionally requires the relevant active tenant, entitlement where applicable, resource ownership and scope; implicit permissions are denied. Owner/admin authority is organization-scoped, not platform-wide. The server derives the actor, not a client role field.

| Resource / action | Owner / delegated administrator | Employee / teacher | Student / guardian | Buyer / seller |
|---|---|---|---|---|
| Organization settings, memberships and role grants | Scoped administrative grant; sensitive ownership transfer needs distinct controls | Only explicitly delegated actions | No | Seller membership alone does not grant organization administration |
| Private catalog costs and financial reports | Explicit finance/cost permission | Only explicit finance/cost permission and authorized scope | No | Buyer no; seller only if separately granted finance access |
| Class attendance, assignments and grade draft | Academic administrative grant | Assigned teacher with relevant action grant | Own published/permitted records only; guardian only verified dependent and granted scope | No |
| Student documents and fee records | Explicit student/finance permissions and purpose | Only assigned, authorized document or finance fields | Own record or verified dependent with permitted scope | No |
| Public listing | Authorized seller can publish and edit own organization's listing | Only delegated catalog grant | Public projection read only | Public projection read; seller edit only when granted |
| Order, refund and message | Only tenant-authorized order/support grant | Only delegated and assigned order/support scope | If buyer, own buyer projection | Buyer sees own order; seller sees only seller-owned order projection; refund requires explicit authority |
| User account and sessions | Own profile/session; never tenant access to another account's credentials | Own account | Own account; guardian does not become account owner | Own account |
| Export and file download | Explicit scoped data/export permission; log and minimize | Only explicit resource and export grant | Own permitted data only | Buyer own permitted order files; seller only scoped tenant files |

Implementation must specify field-level permissions, inheritance, permission grant/revoke, branch/department and assigned-class checks, break-glass support, expiry and audit. Test each cell for allowed and denied variants including cross-tenant guessed IDs, suspended membership and stale sessions. Public discovery cannot reveal private membership or contact verification status.
