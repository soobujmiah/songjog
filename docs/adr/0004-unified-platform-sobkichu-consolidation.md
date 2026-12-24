# 0004 — Songjog is the single product; Sobkichu's backend becomes Songjog's trusted backend

**Status:** accepted (owner directive, 2026-12-22). Archiving Sobkichu is approved only as a later, separately confirmed step.
**Date:** 2026-12-22

## Context

The owner directed that Songjog become the one active product and repository, absorbing every valuable Sobkichu capability, and that Songjog include a complete LMS. The two repositories are complementary rather than overlapping:

- Songjog: a Flutter Android app, local-first SQLite, Bengali-first owner workflows (sales, expenses, customers, products, exports, diagnostics), extensive governance and phase documentation, but no backend, no real authentication and no tenant boundary. [ADR 0001](0001-trusted-multitenant-boundary.md) already requires a trusted backend before connected features.
- Sobkichu: a NestJS + PostgreSQL/PostGIS modular-monolith backend with phone-OTP sessions, multi-role switching, merchant onboarding, NID KYC submission, BD address hierarchy, listings with radius search, orders with DCOG-2021 advance-payment caps, HMAC payment settlement webhooks and a transactional SMS/push outbox, and no mobile client.

## Decision

1. Songjog is a monorepo: `apps/android` (Flutter client) and `backend/` (server). Sobkichu's backend is imported into `backend/` at a recorded commit ([provenance](../../backend/IMPORT_PROVENANCE.md)), keeping its locked stack and ADRs 0001–0005 as the backend's own decisions.
2. This resolves Songjog's open "backend technology" decision for the minimal trusted slice: NestJS, PostgreSQL/PostGIS, Redis, integer money. Hosting, SMS, payment, NID and storage providers remain owner decisions.
3. Authentication is phone-number + OTP (Sobkichu's implementation), with server-issued sessions. The Flutter app keeps working fully offline in local-only mode; signing in is additive and never deletes or uploads local data without an explicit, separate migration step.
4. Sobkichu's roles become Songjog's role model; the server derives authority from the session and held roles, never from a client role field.
5. LMS is a new backend module (`backend/api/src/lms`) plus Flutter screens, following education and LMS architecture (now summarized in [ARCHITECTURE.md](../ARCHITECTURE.md)): draft/published courses, lessons, enrollment, per-learner progress and completion. Paid enrollment is not available until a payment provider is chosen.
6. Sobkichu is no longer developed. It is archived (read-only, history intact) only after migration is verified and the owner says yes.

## Consequences

- Easier: one product, one CI surface, one issue tracker; the Flutter app gains a real backend instead of a hypothetical one; Songjog's phase-2 identity work starts from 238 existing backend tests.
- Harder: the repository now has two toolchains (Flutter and Node) and two sets of CI workflows; backend documents still use Sobkichu's "Phase 1" vocabulary, which differs from Songjog's phase numbering. The mapping is in the consolidation audit (a planning document removed on Dec 23, 2026; see git history).
- Local SQLite business records are still not multi-tenant or synchronized; that remains Songjog phase 9 work under [ADR 0003](0003-local-first-sync.md).
- Alternatives rejected: keeping two repositories (contradicts the directive); rewriting the backend in another stack (discards tested, compliance-aware code); replaying Sobkichu history into Songjog (large, noisy history for little benefit while the original repository remains intact).
