# 0001 — Trusted multi-tenant boundary

**Status:** accepted as a design constraint; not implemented.
**Date:** 2026-12-11

## Context

The current application is local SQLite with one effective profile and no trusted multi-user isolation. The product requires one account with multiple organizations and roles. A UI role selector or a tenant ID supplied by an untrusted client cannot establish authority.

## Decision

Separate central user identity from organization-owned membership and resource records. Enforce authentication, tenant ownership, membership status, action and resource scope in a trusted backend for connected operations. Apply the same boundary to files, reports, search, notifications and jobs. Public marketplace data is a deliberate limited projection. Introduce a minimum backend authorization slice before releasing any connected Phase 2–8 workflow; Phase 9 completes broader synchronization and operations. Existing local functionality remains local and is not described as multi-user secure.

## Consequences and alternatives

A modular monolith provides a simpler transactional start than microservices but still requires backend operations, negative access tests and independent security review. Shared versus separate tenant databases, provider, runtime and hosting remain unresolved in decision ledger (a planning document removed on Dec 23, 2026; see git history). Offline devices cannot receive instantaneous revocation; permitted offline scope and expiry require an explicit policy. Existing local data is imported only through a verified, authorized mapping. See tenant design (a planning document removed on Dec 23, 2026; see git history).
