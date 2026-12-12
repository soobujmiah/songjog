# System architecture — initial baseline

Status: initial documentation review completed. This is a target boundary design, not deployed infrastructure. Current source and gaps: [repository audit](REPOSITORY_AUDIT.md). Existing `../ARCHITECTURE.md` and `../PLATFORM_ARCHITECTURE.md` provide complementary contracts, not implementation evidence.

## Deployment and module boundaries

Flutter presentation consumes application use cases and view models; domain logic defines invariants without depending on widgets or SQLite; repository interfaces isolate local and remote data access. Split features by identity/workspace, capability configuration, finance/inventory, relationships, education/LMS, commerce, communication, reports and subscriptions. Shared design and localization are presentation infrastructure, not permission checks. Avoid migrating working code by wholesale replacement.

A future modular backend is the trust boundary for centralized identity, memberships, permissions, tenant-scoped data and entitlements. It can begin as a modular monolith with a transactional database and private object storage. The API authenticates the caller and resolves the resource and permitted scope server-side; internal module calls and background jobs retain actor and tenant context. Public store discovery uses intentionally public projections and never exposes internal business data. Provider integrations sit behind adapters and authenticated callbacks; external services are not operational merely because an interface exists.

A local store supports explicitly allowed offline operations and caches scoped data. Sync must use durable operation IDs, authenticated device/session context, idempotent retries, versioning, conflict visibility and deletion/revocation rules. The server determines accepted authority and conflicts; the device must not silently overwrite posted financial history. Offline availability and cached-data revocation must be designed together; no client can guarantee immediate revocation while disconnected.

## Dependency ordering

Design system and local safety can progress independently after the documentation gate. Connected workspace, educational and commerce features cannot safely ship before a minimal trusted backend with authorization and tenant isolation, even though the master roadmap calls the broader backend effort phase 9. Build an early backend authorization vertical slice as a prerequisite of connected phases 2–8; phase 9 completes synchronization, operational hardening and commercial integrations. Local-only prototypes must be visibly local and cannot claim cross-user security.

## Core flows

1. Sign-in produces a server-validated session. The server lists only authorized memberships; switching changes the request context, not the authority source.
2. A seller publishes a deliberately sanitized listing. A buyer order snapshots the listing and seller context; server-side finance creates distinct obligations and audit events. Verified provider callbacks, not client assertions, drive real payment state.
3. Institution administrators establish sessions, classes and memberships; teachers, learners and guardians access only their assignments or verified relationships. Fee events link to shared finance while academic data remains separately permissioned.
4. A disconnected client queues only approved operations with stable IDs and displays pending state. On reconnection the server reauthorizes, accepts or rejects each command, and exposes recoverable conflicts. Exact treatment of rejected offline work remains a decision.

## Unresolved

Backend language/framework, identity provider, hosting, data jurisdiction, security key management, sync algorithm and conflict UX are not yet chosen. Evaluate options against operational ownership, security, cost and deployment constraints before implementation; paid infrastructure and production access require owner approval.

## Dependency graph and vertical slices

`Phase 0 documentation → Phase 1 shell/local safety → Phase 2 identity + minimum trusted backend → Phase 3 finance + scoped storage → Phase 4 relationships → Phase 5 education/LMS and Phase 6 commerce → Phase 7 connected communication → Phase 8 advanced modules → Phase 9 sync/commercial/operations completion → Phase 10 release evidence`.

The graph expresses prerequisites for connected delivery, not a requirement to wait until the end for tests or backend security. Small, reversible local UI and test improvements can advance after Phase 0 without waiting for a hosted service, but cannot be sold as secure multi-user functions. Each slice crosses UI/application/domain/data boundaries and includes authorization, migration and tests, rather than building placeholder screens for all roles first. Cross-domain calls use commands and stable references: education fee → finance obligation, marketplace order → seller finance obligation, notification → authorized resource reference. Financial updates and reliable domain events require one transactional boundary or a documented transactional outbox; no cross-service best-effort call may silently lose money.

## Consistency boundaries

Organization scope on operational entities aligns with membership/assignment checks; cross-tenant or global identity references are explicit and cannot confer authority. Education students and marketplace buyers are relationship/identity projections, not an automatic transfer of private CRM records. School fee obligations and marketplace orders retain domain IDs linked to finance records; no posting is duplicated through sync retries. A server outbox or equivalent ensures notification delivery is derived from a committed event without exposing tenant data. Client presentation caches are never authoritative for membership, entitlements, payment or provider settlement. See the [permission matrix](IDENTITY_AND_ACCESS_CONTROL.md), [data contract](DATABASE_AND_DATA_MODEL.md) and [financial lifecycle](BUSINESS_AND_FINANCIAL_ARCHITECTURE.md).
