# 0002 — Exact financial records and auditable corrections

**Status:** accepted as a design constraint; not implemented.
**Date:** 2026-12-11

## Context

Current prices use integer minor units but quantity is `double`/SQLite REAL and posted records can be overwritten. Business, education and commerce need compatible payment, cost, refund and reporting semantics without rewriting historical evidence.

## Decision

Financial calculations, including quantity multiplication, use exact integer/scaled or exact-decimal arithmetic; binary floating point is prohibited. Record currency and historical price/cost on immutable posted entries; related financial effects commit atomically and retries are idempotent. Corrections are linked reversals/adjustments, never silent replacement. Separate revenue, gross profit, operating result, receivable, payable, cash and seller settlement; unknown cost remains unknown.

## Consequences and alternatives

Exact scales, rounding, overflow bounds and single- versus double-entry posting remain a design decision before implementation. Legacy REAL values cannot always recover original user input; preserve original value and past computed result, flag ambiguity and verify a full backup/restore before any migration. Both fixed and variable scale have valid trade-offs; see finance (a planning document removed on Dec 23, 2026; see git history) and data migration (a planning document removed on Dec 23, 2026; see git history). This decision does not claim existing app compliance or statutory accounting compliance.
