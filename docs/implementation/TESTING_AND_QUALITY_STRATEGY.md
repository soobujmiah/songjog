# Testing and quality strategy — initial baseline

Evidence levels: implementation, automated test, current-device verification and acceptance are distinct. Historical results identify their commit/device and never qualify a later build. Current tooling tests: 43 repository-knowledge unit tests passed 2026-12-11 in a temporary PyYAML environment. Initial run failed because PyYAML was missing; no Flutter/Dart executable was found on PATH and no Flutter tests ran. Android APK/AAB builds belong to GitHub Actions (`AI_ASSISTANT.md`), not local Gradle builds.

## Test matrix

- Domain: decimal quantities and monetary bounds/rounding, accounting signs, partial allocations, duplicate IDs, snapshots, reversals, unknown costs and reporting dates/time zones.
- Storage: upgrades from each supported SQLite version, rollback on injected failures, backup/restore, repeated opens and data-preserving legacy quantity conversion. Shared contract tests compare SQLite and in-memory stores.
- UI: onboarding, catalog/customer/sale/expense/receipt end-to-end widgets, empty/loading/error/success, authentication/workspace/role context, Bengali and English rendered text, themes, text scale, narrow/wide/landscape, keyboard and semantics.
- Server: default deny, role/assignment and tenant-negative matrix, invitation expiry/replay, session/recovery, protected files, privacy and enumeration; integration tests for transactional writes and idempotency.
- Product: business sale/partial payment/expense/report; school enrollment/teacher/attendance/results/fees; buyer/seller order/refund; a single account in multiple contexts. Assert both positive and forbidden paths.
- Operational: sync loss/retry/conflicts, concurrency, crash/restart, backup restoration, external callback signatures, performance, dependencies/secrets, threat review and incident recovery. Release-variant Android intent tests must show debug seed paths are inaccessible before any release.

Run `dart format`, `flutter analyze`, `flutter test`, integration tests and authorized CI APK builds when supported; document exact command, commit, result and limits. Device tests use human-authorized ADB-first workflow in repository instructions and must not access real user data destructively. No test name, successful compile or historic CI result substitutes for current end-to-end and security evidence.

## High-priority regression matrix

| Case | Expected invariant | Layer / evidence required |
|---|---|---|
| Exported activity launched explicitly with `seed_profile` or `seed_sale` in release variant | Existing profile and transaction counts/content unchanged; intent ignored | Release-variant Android instrumentation or controlled device test, including cold start and existing app data; retain artifact/build identity. |
| Invoke debug method channel in release | Native handler rejects or does not exist, independent of Dart guard | Release-variant integration test; debug builds still function only as explicitly allowed. |
| SQLite open failure | No misleading durable success; existing data untouched and recovery path visible | Injected open failure, UI and restart tests. |
| Same transaction ID, identical or changed payload | Retry behavior is explicit and idempotent; conflicting write cannot overwrite posting | Shared store contract and server concurrency tests. |
| Fractional quantity, boundary rounding and mixed legacy REAL | Exact specified results; original historical inputs and migration evidence preserved | Unit/property and v1/v2/v3 migration tests; compare old and new totals and flag ambiguous rows. |
| Missing cost followed by a costed line | Summary does not crash or claim known profit for unknown costs | SQLite and in-memory parity tests, ordered combinations. |
| Expense, purchase and partial payment | Revenue, payable, receivable, expenses and result classified correctly | Domain plus persisted end-to-end reports; test period boundaries. |
| Selected sale receipt | Only selected sale's public fields appear, cost and margin absent | Widget/share contract tests in both locales. |
| Tenant A guesses tenant B's ID | No resource, metadata or private existence disclosure without authorization | Backend read/write/search/report/file/notification tests for each role. |
| Membership suspended after offline edit | Sync reauthorizes, rejects unauthorized write and preserves user-visible recovery | Multi-device integration/fault test with explicit policy. |
| Teacher and guardian view student | Only assigned classes and verified permitted dependents visible | Education API and UI integration tests including revoked links. |
| Provider callback replay and partial refund | Signature verified, financial event applied once, allocations reconcile | Provider adapter contract and backend integration tests with test credentials only. |

## CI evidence boundary — 2026-12-11

For documentation-only commit `7c90655`, GitHub PR #14 reported `Analyze + unit/widget tests`, legacy-name audit, repository contract and knowledge-sync test/sync jobs passing; the debug APK job was pending at the time of inspection. These are CI results on that commit, not proof of whole workflow correctness, release-variant security or device verification; later documentation commits require their own CI results. Locally the repository-knowledge suite ran 43 tests successfully in an isolated environment; no local Flutter/Dart executable or device validation was available. Use the actual CI link/status rather than assuming a future run passes.
