# 0003 — Local-first data and authenticated synchronization

**Status:** accepted as a design constraint; synchronization not implemented.
**Date:** 2026-12-11

## Context

Preserving existing SQLite work matters, but local storage alone cannot deliver authenticated cross-device multi-tenant access. Retrying network operations or losing connectivity must not duplicate or silently rewrite financial records.

## Decision

Preserve supported local datasets and migration history. For explicitly approved offline workflows, use a durable outbox with stable operation identities, payload hashes and visible pending/rejected/conflict states. The server authenticates and reauthorizes, performs idempotent processing and returns authoritative state. Posted financial conflicts require explicit corrections; unverified remote data is never silently merged. Data claim into an organization requires explicit authentication, mapping and backup, not contact matching.

## Consequences and alternatives

This adds synchronization and recovery complexity. A server-only online app would simplify revocation but sacrifice the existing local-first objective; unconditional client authority would endanger tenancy and financial integrity. Offline expiry, encryption, revocation and provider choices remain owner/security decisions as documented in sync plan (a planning document removed on Dec 23, 2026; see git history). The existing JSON export is incomplete and is not a restorable backup.
