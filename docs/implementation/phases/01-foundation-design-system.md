# Phase 01 — Core foundation and premium design system

**Status:** IN_PROGRESS. Source-level native security boundary implemented; full phase acceptance and runtime verification are outstanding. Scope and dependencies follow [master plan](../MASTER_IMPLEMENTATION_PLAN.md) and [tracker](../PHASE_TRACKER.md).

## Objectives and scope
Create coherent responsive, accessible bilingual light/dark/system design foundations.

## Existing state
Material 3 green theme and AppText exist; literals and locale refresh gaps remain. See [audit](../REPOSITORY_AUDIT.md) for source evidence.

## Requirements, dependencies and architecture decisions
Phase 0 gate; localized UI must not imply authorization. Identity/workspace UI builds on these shared primitives. See [architecture decisions](../ARCHITECTURE_DECISIONS.md); unresolved choices require review, not invented approvals.

## Implementation tasks and expected modules
Inventory and baseline widgets; implement semantic tokens/themes/components; fix localization propagation and literal text; add responsive layouts and accessible states.

Expected files or modules: apps/android/lib/main.dart, l10n, presentation shared components and widget tests.

## Database and migration impact
No planned schema change; preference migrations only if needed.

## Security and privacy
Do not expose sensitive error details; honor user settings and reduce motion.

## Testing requirements
Widget tests at phone/tablet/landscape, both locales/themes, large text, semantics, keyboard; format/analyze.

## Acceptance criteria and completion evidence
Both themes and system selection work; representative flows are localized and usable at multiple sizes; automated evidence and device results recorded. Evidence must include command, commit/artifact, outcome and limits, plus device verification where required. Compilation or a documented design alone does not meet acceptance.

### Measurable acceptance checks

- [ ] Render representative onboarding, workspace, settings and receipt flows in Bangla and English under light, dark and system settings; verify live locale/theme changes and persistence.
- [ ] Exercise small phone, large phone, tablet and landscape at increased text scale; no overflow or inaccessible action in tested scenarios.
- [ ] Verify semantic labels, keyboard focus and reduced-motion behavior; widget tests assert loading, error, empty and success states.

## Work performed, results and remaining work
The production `MainActivity` is now a minimal Flutter activity; debug method-channel helpers live in `src/debug` and a debug-only launcher overlay. External `test_action` intent dispatch was removed. `tools/tests/test_android_debug_boundary.py` passed three local static tests; CI executes them. These tests examine source/manifest declarations and do not establish merged-manifest, runtime or release-variant device behavior. CI on commit `073c2ad` passed Flutter analysis/unit-widget tests and the debug APK build (run `48836149450`); release-variant and physical-device verification remain pending. No production data or SQLite schema was modified. Debug intent-based seeding is intentionally removed; debug channel support remains debug-only.

Receipt follow-up: transaction details now passes the selected sale to the text preview; price/date labels are localized and an English/Bangla widget regression checks selected content and absence of private cost. Flutter widget tests passed in CI run `48837795224` on `a528708`; it does not create a complete invoice/PDF/print flow or solve floating-point financial calculations.

Remaining: verify the actual release and debug variants, test explicit intents and native method-channel access on an appropriate release build, address SQLite fallback, then implement and verify shared design/localization/accessibility requirements. Exact commands and results must be added when available; do not mark this phase accepted on static tests.

## Known issues and next-phase dependencies
See [known issues](../KNOWN_ISSUES.md). Identity/workspace UI builds on these shared primitives.

## CI investigation — receipt regression

On commit `676b8d3`, CI run `48837376461` passed static Android boundary checks and Flutter analysis but `flutter test` failed; debug APK was skipped. The log download returned EOF in this environment, so the failure cause was not confirmed. The receipt preview was made scrollable to address a plausible constrained-sheet overflow, and CI now emits the tail of failed test output as an annotation for diagnosis. Subsequent CI run `48837795224` on `a528708` passed Flutter analysis/tests and the debug APK build. The exact cause of the earlier failed run remains unknown; device and release-variant verification still remain.

## SQLite failure recovery — implementation in progress

`AppServices.create` no longer falls back to `InMemoryStore` when opening SQLite fails; it reports a typed error. A localized startup retry screen blocks onboarding and writes, and profile-read errors receive the same fail-closed screen instead of being treated as an empty workspace. Retry does not delete or reset the database. Added tests inject open/read failures, verify no raw exception in UI, retry behavior in both locales and preservation of an unrelated existing file. These Flutter tests have not yet run; they do not replace actual SQLite corruption/upgrade, device recovery or full backup/restore tests. Static Android boundary tests still pass locally.

### Storage recovery CI follow-up

CI run `48840453600` on `45f195e` passed static boundary checks and Flutter analysis but failed widget tests after tapping retry; the debug APK job was skipped. The captured failure shows retry did not reach the welcome page and a tap-handler exception occurred. The retry callbacks used expression-bodied `setState` callbacks that returned the assigned `Future`; they are now changed to synchronous block callbacks. This is a source-level correction pending the next CI run; no device verification is claimed.

CI run `48840832401` on `76ea668` passed analysis and the new storage retry tests, but an older settings test failed: it expected a profile-read error to open onboarding so it could test a separate export failure. That expectation conflicts with the new fail-closed behavior. The settings test now uses a readable startup store and injects failure specifically into the export service; the separate new profile-read test covers the fail-closed path. The correction requires a fresh CI run.

CI run `48841225760` on `c7b7b06` passed Flutter analysis, all unit/widget tests (including injected failure and retry), and the debug APK build. Repository-contract, legacy-name and knowledge sync checks passed. The unrelated-file sentinel is not an actual SQLite preservation test; corruption, migration failure, non-storage startup error classification and physical-device behavior remain open.

### Failed SQLite upgrade rollback

CI run `48848490019` on `33f813a` passed Flutter analysis/unit/widget tests and debug APK. A new file-backed SQLite FFI test creates a deliberately inconsistent v1 schema, forces v3 upgrade failure after the v2 steps, retries twice through `AppServices.create`, and checks that version, profile, sale row, column and index changes rolled back. After a test-only removal of the artificial conflict, it reopens and verifies the original records. This is one controlled migration-failure scenario, not a general repair procedure, corruption test, comprehensive migration validation, or physical-device test. Other checks also passed.

### Release-variant structural boundary check

CI `48858898284` on `63e9125` passed Flutter analysis/tests, debug APK build and the new release-boundary job. That job builds a debug-signed, unshrunk, non-distributable release-variant APK without uploading it; it checks the merged manifest for the expected exported launcher, absence of debug activity/channel references, and checks all APK DEX files for the debug activity descriptor. Seven local Python tests include synthetic acceptance/rejection cases. This is structural evidence for that CI artifact only, not runtime explicit-intent/method-channel testing, a production-signed build, device verification, or general security assurance.

### Live language selection

Settings now updates immediately without dismissing, the workspace listens for language changes even when it was opened by onboarding, and the selected language is saved and loaded on startup. Widget tests cover changes in both directions, persistence with mocked preferences, and the onboarding-created workspace route. CI run `48928575274` on `3ca7ad6` passed analysis but the onboarding widget test initially failed before opening settings; after waiting for the form rebuild, CI run `48928737036` on `495ce58` passed analysis and all Flutter tests, plus the release-variant structural boundary. Its debug APK job failed; the job log endpoint returned EOF, so the cause is unknown and a fresh run is required. These tests do not establish full-app localization, device persistence, accessibility or phase acceptance.

### Responsive workspace actions

The five workspace actions now wrap into two, three or five columns according to available width and text scaling instead of a fixed row. Action tiles expose button semantics and have a minimum 48dp height. CI `48931949228` on `7aa7ec4` passed Flutter analysis, unit/widget tests, debug APK and the release-variant structural check. Widget tests cover a 320×720 logical-pixel viewport at 1.5 text scale and a 1024×768 viewport at normal scale, in both locales; they inspect the Products action's dimensions, label, button/tap semantics and navigation. This does not cover every action's semantics, larger scales, landscape phone, real screen readers, device behavior or complete design system. Initial CI runs exposed obsolete test semantics APIs and a semantics-handle lifecycle issue, both corrected before the passing run.

The earlier locale change also passed a full fresh CI run `48929384627` on `8fa13f6`, including debug APK and release-boundary jobs. The cause of the prior failed debug APK run remains unknown; it is not inferred from the subsequent pass.

### User-reviewed support report milestone — pending CI/device validation

The requested post-install reporting workflow is being added under Settings → Support report. Users can preview a compact JSON summary and explicitly copy it or share a saved file. It includes app/build and OS/device metadata, selected language and retained diagnostic-event counts by allowlisted level/category; it excludes diagnostic free-text messages, exceptions, stack traces, event details and business rows. Device/build metadata may still identify a device, so the preview warns users to review it. Nothing is automatically transmitted. CI-built APKs receive the checked-out GitHub SHA using a Dart build define; builds without it show `unknown`. The separate pre-existing detailed diagnostic export can include private free text and is now labeled accordingly; it is not the support summary. Actual Android clipboard, share sheet, persistence and user-review workflows still need device testing. The feature is not a complete crash reporting service, backup, or a substitute for reproducing issues. Flutter tests and build are pending CI.

CI `48940374293` on `b31d54f` passed Flutter analysis/tests, debug APK, release structural boundary and repo-contract. Unit tests verify summary fields, revision validation and omission of supplied event secrets; widget tests cover preview, copy and explicit sharing in both locales using mocked platform/adapter services. Earlier widget test failures exposed scrolling and snackbar timing assumptions, which were corrected; the first test run was superseded while still running. Android clipboard/share-sheet/device behavior remains unverified. See the Android support-report procedure in `docs/PHYSICAL_DEVICE_VALIDATION.md`.

### Android feedback upgrade milestone — in progress

The owner requested working light/dark selection, expense correctness, a useful management dashboard, broader settings, safer customer lifecycle and richer organization categories. See [the researched scope and phased gates](../OWNER_FEEDBACK_UPGRADE.md). In the current change, new expense entries record the total as paid (rather than a paid status with zero paid); quantity defaults to one and expense/purchase save labels differ. Existing records are not rewritten. Local summary logic is shared across stores, applies inclusive instant boundaries, restricts receivables to sales, and reports gross profit as unknown when any sale line lacks cost instead of crashing or presenting incomplete profit as net. Added tests are pending CI and do not address exact fractional quantities, full accounting or historical correction. Theme, taxonomy, full dashboard, settings and auto-customer association remain open.
