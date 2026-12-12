# Session handoff — 2026-12-12

## Mission and current state

Continue the documentation-first, phase-by-phase development of Songjog into a secure business, education, commerce and relationship platform. Initial audit, architecture and twelve-point review are complete; **Phase 0 acceptance covers documentation only**. Phase 1 and the owner-feedback upgrade are **IN_PROGRESS**. Do not claim the entire product, financial system, backend, security or Android release is complete. See [phase tracker](PHASE_TRACKER.md), [owner-feedback upgrade](OWNER_FEEDBACK_UPGRADE.md), [known issues](KNOWN_ISSUES.md) and phase files.

The owner prefers continuous substantive work rather than pausing for blockers, and will test useful debug milestones on Android and report results. Continue independent work when device testing, paid services or external credentials are unavailable. Follow the repository's build authority: APK/AAB builds only via GitHub Actions. Preserve historical records and never perform destructive repair, financially consequential operations or unverified merges. Do not publish debug-signed builds as releases or ask users to clear app data to troubleshoot.

## Verified evidence at handoff

- PR #14 branch `arena/6b461a78-songjog`, code at `f3b1acd` and evidence documentation through `1c3d104`: CI run [48946527852](https://github.com/soobujmiah/songjog/actions/runs/48946527852) on `1c3d104` passed Flutter analysis/tests, debug APK and release-variant structural boundary. Repository contract, knowledge sync and legacy-name audit also passed. Flutter and Dart were unavailable locally; Python source-boundary tests passed locally.
- A [debug APK artifact](https://github.com/soobujmiah/songjog/actions/runs/48946527852/artifacts/16605500977) was offered for dummy-data testing. It is debug-signed, not production qualified; CI signing keys may differ across runs. Do not uninstall or clear prior data to force installation. Newly added organization enum values may not be readable by older binaries; downgrades are not qualified.
- The owner supplied one debug diagnostic file after testing. It reported startup and a successful transaction but no recorded transaction error, so it does **not** establish why their reported expense problem occurred. Do not commit or reproduce the file or private device details. Ask for device steps and a reviewed support summary when the owner chooses to report results.
- PR #13 (`docs/reconcile-release-claims`, head `16baa50e27b4a48562a14a36a496b00fef00242d`) was audited; its 14-flow acceptance findings were reconciled in current documentation. It remains open at handoff and has not been merged or closed. Review its current state independently before any disposition.
- SKB `soobujmiah/skb` context and knowledge-return paths returned HTTP 403 earlier; no external context was inferred. See [knowledge return](../KNOWLEDGE_RETURN.md) for local observations and retry only when access permits.

## Implemented but not device-qualified

- Localized system/light/dark setting; immediate persistence is covered by mocked preferences/widget tests, not real Android restart testing. Individual hard-coded colors, contrast and theme coverage remain incomplete.
- New expenses use default quantity one and record full amount paid consistently; prior expense rows were not rewritten. SQLite and in-memory summaries share inclusive time boundaries, expense totals, sale-only receivables and unknown-cost gross-profit behavior. Dashboard uses all-time receivables, today's sales/expense/gross profit, and a retry state on load failure. These are not a complete accounting model. Fractional quantity remains binary floating point; transaction IDs may overwrite history. Summary currently loads all transactions and is not validated at scale.
- Two existing top-level workspace kinds remain; onboarding options are filtered and expanded for businesses and institutions. Categories are classification only, not implemented education/healthcare workflows. New enum names are forward-readable only by updated code; old builds may fail to read them.
- User-reviewed Settings → Support report previews app/build/device information and aggregated event counts, with explicit copy/share. Its summary excludes event free text and business rows but device metadata can identify the user. Existing detailed diagnostics may contain sensitive free text and must be reviewed before sharing. No automatic telemetry is implemented; support report is unavailable when startup fails before Settings.
- Native debug controls are isolated in debug source sets and external seed-intent dispatch removed. CI inspects a debug-signed, unshrunk release variant's merged manifest and DEX. This is not runtime/device proof, production signing or security certification.

## Priority continuation

1. Develop the owner-feedback milestone in [OWNER_FEEDBACK_UPGRADE.md](OWNER_FEEDBACK_UPGRADE.md): improve a data-backed dashboard and settings; validate expense flows and reporting with SQLite, localized UI and Android feedback. Do not mislabel gross as net, mix payables with receivables, or infer a trustworthy cash balance.
2. Expand theme/accessibility coverage, responsive layouts, error handling and two-language usability. Validate app startup/restart, both themes and support copy/share on Android when device feedback is available.
3. Design customer linkage from sales/service workflows around explicit consent, stable identity, deduplication and atomic local writes; automatic cross-account linkage/sync requires trusted backend authorization and tenant isolation. It is not implemented today.
4. Plan robust, forward/backward-compatible organization taxonomy and safe migrations. Do not erase or rewrite user data to resolve compatibility problems.
5. Address exact fractional quantity arithmetic, immutable posting/reversal, migration/backup/restore, server-enforced multi-tenancy and release security before claiming finance or production readiness. Keep working independently where these gates do not block progress.

At the end of the next session, record actual CI/device outcomes, reconcile docs and PR state, conduct the SKB knowledge-return review, and push work on the Arena-assigned branch. A merged code PR would not mean device qualification or production readiness.
