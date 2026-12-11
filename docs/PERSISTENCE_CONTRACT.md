# Persistence Contract

## Goal

The application must be offline-first for normal owner operations. UI and domain code must not depend directly on a specific database engine.

## Required guarantees

1. Every saved business/workspace record has an explicit owner/workspace scope.
2. Transaction IDs are stable and unique.
3. Monetary values use integer minor units.
4. Writes are atomic at the transaction boundary.
5. A successful write is durable before the UI reports success.
6. Re-opening the application must recover saved records.
7. Schema changes use explicit migrations.
8. Deletes of posted financial records are prohibited; corrective records are used instead.
9. Export must produce a portable, human-readable representation plus a machine-restorable representation where supported.
10. Sensitive local data is protected by the platform's secure storage/encryption capabilities where available.

## Current implementation boundary

As inspected on 2026-12-11, `LocalStore` is the storage abstraction and `SqliteStore` uses schema v3 with foreign keys enabled and explicit upgrade branches. SQLite transaction headers and lines are written atomically. `AppServices.create` now fails closed when SQLite fails instead of using volatile `InMemoryStore`; a localized retry screen prevents entry while storage is unavailable. Injected failure tests passed CI on `c7b7b06`, and a controlled file-backed failed-migration rollback test passed on `33f813a`; other migration failures, corruption and device behavior remain unverified; backup/restore remains incomplete. The profile loader selects one profile and operational rows lack workspace scope.

**Posted records are not immutable at the storage boundary.** `saveTransaction` replaces an existing transaction ID and deletes/reinserts lines; the in-memory implementation likewise replaces by ID. The lack of a delete method does not prevent overwrite. No idempotency, reversal or audit guarantee follows from this behavior. A collision could overwrite historical data. `transaction_lines.quantity` is SQLite `REAL`, and totals multiply price by `double`, so storing prices as integer minor units does not ensure exact calculations for fractional quantities. See [the current audit](implementation/REPOSITORY_AUDIT.md) and [known issues](implementation/KNOWN_ISSUES.md).

Tests exist for reopening and loading a profile and a multi-line transaction, but have not been rerun for this audit. The historical evidence below is tied to its original build and must not be interpreted as current verification. Migration, immutable posting, workspace isolation and interrupted-write recovery require explicit tests.

## Testing gates — current status at `9e25997`, CI `33006998608` (92/92)

- Save and reload after process restart — VERIFIED historically via device artifacts (persistent JSONL log survived force-stop → restart, all session-1 events survived, transactions survived) + unit tests via store reopen + device Record 3 (2 app_start + 4 sales survived restart)
- Multiple workspace isolation — FUTURE (single profile currently)
- Transaction ordering — VERIFIED via `loadTransactions` ordered `created_at DESC`
- Duplicate ID prevention — NOT ESTABLISHED: same-ID writes replace existing data; rejecting empty lines is unrelated to ID collision protection.
- Migration from each supported schema version — UNVERIFIED (v1→v2 and v2→v3 branches exist; `sqlite_store_test.dart` contains no upgrade test).
- Interrupted write recovery — UNVERIFIED
- Export/import round trip — PARTIAL (export verified, import not)
- Large transaction history performance — UNVERIFIED
