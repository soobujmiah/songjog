# Knowledge Return — Songjog (সংযোগ)

**Date:** 2026-08-26
**Status:** Open engineering knowledge-return record

## New product decisions

1. Add a first-class **Local Service / MFS / Digital Shop** business category.
2. Cover bKash/Nagad-style service records, Flexiload/recharge, computer service, printing, photocopy, scan, typing/composition, lamination, online service centers, accessories, and mixed local businesses.
3. Songjog records the business owner's operational details for external services; it does not pretend to replace or become the authoritative ledger of the external provider.
4. MFS/service records may include customer name, mobile number, transaction/service amount, reference, date/time, and private commission/cost basis.
5. Product and service definitions support a **private actual cost/cost basis** and a **public/customer selling price**.
6. Profit/margin is derived automatically and retained in business-private financial reporting.
7. Public/shared/printed product and service views must never expose actual cost or internal margin.
8. Authorized owner/admin views may expose cost and margin; staff access is permission-controlled.
9. Historical sales preserve the cost basis used at the time of the transaction so later catalog changes do not silently rewrite historical profitability.
10. Reports must provide daily, weekly, monthly, yearly and custom-period profitability, including product, service and commission breakdowns.
11. Returns/refunds/adjustments must reverse or adjust the appropriate financial effects while preserving historical evidence.
12. The daily workflow should be sufficient for ordinary business operation without requiring a parallel paper khata for routine bookkeeping.
13. Bengali-first and English-first UI modes must keep application-owned UI text pure to the selected language.
14. User-data export and diagnostic export are mandatory product capabilities; diagnostic exports must redact secrets and credentials.

## SKB return

This record is a deliberate knowledge-return artifact: the product decisions above must remain available to future AI sessions through the project repository and should be reflected back into the broader SKB project knowledge when the Songjog milestone is closed.

## Evidence boundary

No implementation, test result, CI result, provider integration, or external transaction access is claimed by this document. These are product/architecture decisions pending implementation and verification.

## Next milestone

Update the domain/data model and acceptance criteria for private cost, selling price, service transaction details, commission-based services, profit calculation, returns, education workflows, healthcare workflows, and export/diagnostic capabilities before beginning the production UI implementation.

## Pending return — 2026-12-11 transformation audit

**Classification:** UNCERTAIN / pending verification; do not promote preliminary findings as completed product decisions. The owner has requested an expanded unified ecosystem and a mandatory documentation-first gate. The local audit is in `docs/implementation/REPOSITORY_AUDIT.md`; progress and open work are in `docs/implementation/PHASE_TRACKER.md`. SKB context access returned HTTP 403, so the canonical external knowledge-return procedure could not be checked. Review and classify durable findings after the comprehensive audit; no external write was attempted.

### Pending classification update

- **NEW — verified source observation, not device-tested:** exported Android `MainActivity` processes `test_action` seeding extras without a debug guard in `onCreate`; native profile seeding deletes existing profile rows. Release-blocking risk and test requirements are documented in `docs/implementation/SECURITY_AND_PRIVACY_PLAN.md`.
- **CONTRADICTION — verified source observation:** the former persistence contract described posted transactions as immutable, whereas SQLite and in-memory stores replace existing IDs. Corrected locally in `docs/PERSISTENCE_CONTRACT.md`.
- **UNCERTAIN — pending owner/security review:** target ecosystem architecture and implementation sequence are drafts; external SKB context and return policy remain unavailable due to HTTP 403. No external knowledge update was made.

### 2026-12-11 Phase 0 documentation review

**Classification: UPDATE, project-local verified baseline.** The initial transformation documentation and twelve-point review are complete; implementation remains not started. The trusted-tenant, exact-finance and local-first boundaries are recorded as design-constraint ADRs, not deployed capabilities. Release-blocking risks and owner-dependent choices remain listed in `docs/implementation/`. External SKB write was not attempted because required context returned HTTP 403; return this item after access is restored and the external knowledge-return policy can be checked.

### 2026-12-11 Phase 1 source mitigation — pending verification

**Classification: UPDATE, source observation only.** Production `MainActivity` no longer contains test-control handlers; debug controls are isolated in a debug activity/source set and external seed-intent dispatch was removed. Three static checks passed locally. CI, release-variant and device behavior are not yet verified; the release blocker remains open. PR #13's 14-flow source audit has been incorporated into the current branch documentation; the PR itself remains open.

### 2026-12-11 selected-sale receipt change — pending test

**Classification: UPDATE, source observation only.** The transaction-detail sheet now receives the selected record instead of an empty record. Receipt date and price labels respect Bangla/English display, and a widget regression covers selected content and private-cost omission. Flutter/device validation has not run for this change; it is not a complete invoice/print capability.

### 2026-12-11 CI verification — Phase 1 partial

**Classification: UPDATE, verified CI evidence.** PR #14 commit `a528708` passed Flutter analysis/unit-widget tests and debug APK build in run `48837795224`, including selected-sale receipt preview checks. A prior receipt test run failed, but logs were inaccessible and its cause remains unknown. No release-variant intent/security test or physical-device qualification was performed; release remains blocked.

### 2026-12-11 storage startup recovery — pending CI

**Classification: UPDATE, source observation only.** SQLite open failure no longer falls back to editable in-memory storage; startup and profile-read failures show a localized retry screen without resetting data. Injected-failure tests were added but not yet run in Flutter or on a device. Full corrupted-database recovery, backup and restore remain open.

**Verification update:** CI run `48841225760` on `c7b7b06` passed Flutter analysis, unit/widget tests and debug APK. Injected error/retry tests pass; no real SQLite corruption/recovery or device validation is implied. SKB return remains blocked by the previously observed HTTP 403.

**SQLite rollback evidence:** CI run `48848490019` on `33f813a` passed a file-backed SQLite FFI failed-v1-to-v3-upgrade test; repeated opens failed closed, partial v2 schema changes rolled back, and seeded profile/sale rows remained. Test-only schema repair allowed subsequent reopening. This does not establish production/device recovery or validate all migration scenarios. SKB access remains blocked by the earlier HTTP 403.

**Release-boundary evidence:** CI `48858898284` on `63e9125` passed a merged-release-manifest and unshrunk APK DEX check for the known debug activity boundary. The APK was debug-signed, CI-only, not published. Runtime intent/channel behavior, physical devices, production signing and general security remain unverified. SKB knowledge return remains blocked by previously observed HTTP 403.

**Locale propagation update:** live Settings/workspace language selection and mocked preference persistence passed Flutter widget tests in CI `48928737036` on `495ce58`, including onboarding-created workspace navigation. The debug APK job failed, and the log endpoint returned EOF; no cause or full build success can be claimed. Complete localization and real-device persistence remain unverified. SKB return remains blocked by the prior HTTP 403.

**Workspace responsive evidence:** CI `48931949228` on `7aa7ec4` passed Flutter analysis/tests, debug APK and release structural boundary. Workspace actions now wrap; tests cover 320×720 at 1.5 text scale and 1024×768 at normal scale in both locales, and verify Products action dimensions, button/tap semantics and navigation. No device, real screen-reader or comprehensive accessibility qualification is implied. The locale changes also passed a fresh full CI run `48929384627` on `8fa13f6`; the prior debug build failure cause remains unknown. SKB return remains blocked by the previously observed HTTP 403.

**Support-report implementation, pending CI/device tests:** Settings now includes a user-previewed summary with app/build/device metadata, selected language and bounded event counts; explicit copy or file share only. It omits event free text/details and business rows but device metadata itself can be sensitive. The older detailed diagnostics export can still contain private free text and is labeled accordingly. CI APK builds embed the checkout revision; absent defines show unknown. The summary is not automatic crash telemetry or a backup. SKB access remains blocked by the previously observed HTTP 403.

**Support-report verification update:** CI `48940374293` on `b31d54f` passed Flutter analysis/tests, debug APK, release structural boundary and repo-contract. Tests use mocks for clipboard/sharing and verify omission of supplied private event data; device behavior and startup-failure access remain open. Test instructions are in `docs/PHYSICAL_DEVICE_VALIDATION.md`. No automatic upload or full diagnostic/backup capability is claimed.

**Owner feedback update:** CI `48945890536` on `f3b1acd` passed Flutter tests/analysis, debug APK and release structural boundary. New expenses are recorded as paid for their full amount; existing rows are not rewritten. Memory/SQLite summaries share date, missing-cost and receivable semantics; gross profit is not labeled net. Appearance and kind-filtered categories were added. This does not establish device verification, exact fractional quantities, complete accounting or automatic customer association. New category enum names can be unreadable to older builds. SKB return remains blocked by prior HTTP 403.
