# Implementation tracker

Updated 2026-12-11. The initial documentation-first gate is **complete**; Phase 1 implementation is **IN_PROGRESS**. Design documentation and historical test results are not implemented or verified features.

| Phase | Status | Evidence / prerequisite |
|---|---|---|
| 0 — audit, documentation and review | ACCEPTED | Initial [audit](REPOSITORY_AUDIT.md), 19 required architecture/planning documents, 11 phase documents and [twelve-point review](DOCUMENTATION_REVIEW.md) completed. Scope limitations and owner-dependent decisions remain recorded; acceptance covers documentation only. |
| 1 — foundation and design system | IN_PROGRESS | Native test controls moved to debug-only activity/source set; external test-intent dispatch removed. Three static source-boundary tests pass locally. CI debug build and Flutter analysis/tests passed on `073c2ad`; release-variant/device verification remains required. Selected-sale receipt widget test failed in CI on `676b8d3`; failure logs were inaccessible. A scrollable preview and CI diagnostic annotation are proposed and need verification. SQLite recovery and design system remain open. |
| 2 — identity and workspaces | NOT_STARTED | Minimum trusted backend authorization must precede connected workflows. |
| 3 — business and financial core | NOT_STARTED | Exact arithmetic, legacy migration, audit and posting decisions/tests required. |
| 4 — CRM | NOT_STARTED | Requires identity, tenant boundaries and consent model. |
| 5 — education and LMS | NOT_STARTED | Requires tenant, membership, relationships and finance foundations. |
| 6 — marketplace | NOT_STARTED | Requires tenant, identity, financial and order boundaries. |
| 7 — communication | NOT_STARTED | Requires authorization and privacy rules. |
| 8 — advanced modules | NOT_STARTED | Requires validated shared foundations. |
| 9 — backend, sync and commercial | NOT_STARTED | Minimal trusted backend is prerequisite to phases 2–8 connected release; this phase completes wider sync, operations and commercial infrastructure. |
| 10 — quality and release | NOT_STARTED | Continuous verification applies to every phase; final release gates require evidence. |

Statuses are NOT_STARTED, IN_PROGRESS, BLOCKED, IMPLEMENTED, TESTED, DEVICE_VERIFIED, ACCEPTED. These are distinct levels of evidence. Phase 0 acceptance is documentation-only; no product phase is complete, tested end-to-end, device-verified or accepted under this directive.

## Evidence and blockers

- Required-document and phase-section/link structural check passed (19 documents, 11 phase files). Local repository-knowledge tests: 43 passed; repository state verification returned 0 findings; documentation bridge and whitespace checks passed.
- GitHub PR #14 at `073c2ad`: Flutter analyze/unit-widget tests, debug APK build, legacy-name audit, repository contract and knowledge sync passed. Receipt changes after that commit have not been tested yet. Release-variant/device results must be checked separately. No local Flutter/Dart executable was found; no current device or release-variant security test was run.
- Critical release blocker: native test-intent path has been moved out of production source and intent dispatch removed, but release-variant/merged-manifest and device verification have not yet been performed; see [security plan](SECURITY_AND_PRIVACY_PLAN.md). SQLite fallback, floating-point quantities, transaction replacement, reporting/receipt and other issues remain open in [known issues](KNOWN_ISSUES.md).
- SKB context returned HTTP 403. Hosting, identity/payment providers, legal consent/retention, offline grace and production recovery targets remain owner-dependent; exact finance representation/rounding/posting model require explicit technical design before migration. See [decision ledger](ARCHITECTURE_DECISIONS.md).

## Safest next actions

1. Verify the Phase 1 native source-set change using CI debug build and release-variant merged-manifest / explicit-intent / native-channel tests; record exact build and device evidence. The three local static tests do not prove runtime security.
2. Address SQLite-open failure with explicit user-visible durable-state handling and tests; preserve existing data. Run the selected-sale receipt widget test and move incrementally through design/localization foundation.
3. Keep Phase 1 and every feature at their actual status, document known limitations, and run relevant tests. Never merge unverified work or claim release readiness from documentation, compilation or a historical device record.

## PR #13 reconciliation

The source-backed substance of open PR #13 is incorporated into `docs/MVP_ACCEPTANCE.md` as a 14-flow status table, with release, privacy and historical-device evidence caveats already reconciled elsewhere. PR #13 itself has not been merged or closed; independent review and any eventual disposition remain a GitHub action, not assumed by this tracker.

- Receipt test run `48837376461` on `676b8d3` failed at Flutter tests after analysis passed; logs returned EOF. The scrollable-sheet change is a hypothesis, not a verified fix. Debug APK job was skipped.
