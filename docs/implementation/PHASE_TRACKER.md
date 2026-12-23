# Implementation tracker

Updated 2026-12-12. The initial documentation-first gate is **complete**; Phase 1 implementation is **IN_PROGRESS**. Design documentation and historical test results are not implemented or verified features.

| Phase | Status | Evidence / prerequisite |
|---|---|---|
| 0 — audit, documentation and review | ACCEPTED | Initial [audit](REPOSITORY_AUDIT.md), 19 required architecture/planning documents, 11 phase documents and [twelve-point review](DOCUMENTATION_REVIEW.md) completed. Scope limitations and owner-dependent decisions remain recorded; acceptance covers documentation only. |
| 1 — foundation and design system | IN_PROGRESS | Native test controls moved to debug-only activity/source set; external test-intent dispatch removed. Three static source-boundary tests pass locally. CI Flutter analysis/tests, debug APK and release structural checks passed on `1c3d104` (run `48946527852`), including owner-feedback changes. Release-variant/device verification remains required; SQLite open/profile-read failures now fail closed with localized retry; injected tests and the full Flutter suite passed CI on `c7b7b06`. Real database recovery and device verification remain open; design system remains open. |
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
- GitHub PR #14 at `1c3d104`: Flutter analysis/unit-widget tests, debug APK, release-variant structural checks, legacy-name audit, repository contract and knowledge sync passed. No local Flutter/Dart executable was found. Release-variant runtime and device security tests have not been run.
- Critical release blocker: native test-intent path has been moved out of production source and intent dispatch removed, and a CI release-variant merged-manifest/DEX check passed on `63e9125`, but explicit-intent, channel and device verification have not been performed; see [security plan](SECURITY_AND_PRIVACY_PLAN.md). The SQLite fallback is removed and injected recovery tests passed CI, but actual database and device recovery remain unverified; floating-point quantities, transaction replacement, financial reporting and other issues remain open in [known issues](KNOWN_ISSUES.md).
- SKB context returned HTTP 403. Hosting, identity/payment providers, legal consent/retention, offline grace and production recovery targets remain owner-dependent; exact finance representation/rounding/posting model require explicit technical design before migration. See [decision ledger](ARCHITECTURE_DECISIONS.md).

## Safest next actions

1. Verify release-variant explicit-intent and native-channel behavior on a device; CI source, merged-manifest and DEX checks do not prove runtime security.
2. Verify SQLite-open and profile-read failures and localized retry on device; run actual database migration/corruption/recovery tests before asserting durability. Then move incrementally through design/localization foundation.
3. Keep Phase 1 and every feature at their actual status, document known limitations, and run relevant tests. Never merge unverified work or claim release readiness from documentation, compilation or a historical device record.

## PR #13 reconciliation

The source-backed substance of open PR #13 is incorporated into `docs/MVP_ACCEPTANCE.md` as a 14-flow status table, with release, privacy and historical-device evidence caveats already reconciled elsewhere. PR #13 itself has not been merged or closed; independent review and any eventual disposition remain a GitHub action, not assumed by this tracker.

- Receipt test run `48837376461` on `676b8d3` failed at Flutter tests after analysis passed; logs returned EOF and the exact cause is unknown. With a scrollable preview, subsequent run `48837795224` on `a528708` passed Flutter tests and the debug APK build. No device/real share validation is claimed.

- Storage recovery CI run `48840453600` on `45f195e` failed widget tests following retry; analysis passed and the debug APK was skipped. Retry `setState` callbacks have been changed to synchronous blocks; verification is pending.
- CI run `48840832401` on `76ea668` exposed a legacy settings test that depended on onboarding after a profile-read error. Test isolation was corrected to inject only export failure; new storage retry tests passed in that run. Full-suite verification remains pending.

- CI run `48841225760` on `c7b7b06` passed Flutter analysis, unit/widget tests including injected recovery tests, and debug APK; repo-contract, legacy-name and knowledge-sync checks also passed. The preservation test uses an unrelated sentinel file, not a real SQLite database.
- CI `48848490019` on `33f813a` passed a controlled file-backed SQLite failed-upgrade rollback/retry test, analysis and debug APK. Device testing, corruption and other migration scenarios remain open.

- CI `48858898284` on `63e9125`: Flutter analysis/tests, debug APK and new release-variant manifest/DEX boundary check passed. The release APK was debug-signed, unshrunk, CI-only and not published; runtime and production signing remain unverified.
- Live Settings/workspace language updates and mocked preference persistence were implemented. CI `48928737036` on `495ce58` passed Flutter analysis/tests and release-boundary check, but its debug APK job failed with inaccessible logs; reason unknown, verification of the build remains open.
- CI `48931949228` on `7aa7ec4` passed Flutter tests, analysis, debug APK and release structural boundary. Workspace actions wrap responsively; widget tests cover two viewport/text-scale combinations in both locales and Products semantics/navigation. This is partial accessibility evidence, not device or full-design-system qualification.
- Fresh locale CI `48929384627` on `8fa13f6` passed debug APK and all other checks; earlier failed build cause remains unknown.
- Support-report milestone implemented; CI `48940374293` on `b31d54f` passed Flutter analysis/tests and both debug APK and release structural checks. Android clipboard/share-sheet and startup-failure access remain unverified; report preview includes potentially identifying device metadata and excludes raw event text/business rows.

- Owner feedback upgrade CI `48945890536` on `f3b1acd` passed analysis/tests, debug APK and release structural boundary: expense entry/summary, localized appearance, category selection, older receivables and dashboard retry. No automatic customer linkage, complete accounting, device verification or production readiness is claimed. See [upgrade scope](OWNER_FEEDBACK_UPGRADE.md).

## Session handoff

See [SESSION_HANDOFF.md](SESSION_HANDOFF.md) for the latest owner feedback, verified commits, test artifact, unresolved risks and next actions. PR merge status must be checked live; merging code does not qualify a production release.

## Unified platform branch (`feature/unified-platform`, 2026-12-22)

Work toward the owner's single-product directive (Sobkichu consolidation, type-based dashboards, LMS, central account). Status levels below follow this tracker: IMPLEMENTED means code exists; TESTED means unit/widget or integration tests passed in GitHub Actions. Nothing here is DEVICE_VERIFIED or ACCEPTED. No pull request is open.

| Area | Status | Evidence |
|---|---|---|
| Sobkichu backend imported as `backend/` with provenance | TESTED | `f8efac8`; Backend API, Schema, i18n and Docs CI green (runs 51132629017, 51132629028, 51132629064, 51132629090). See [consolidation audit](SOBKICHU_CONSOLIDATION_AUDIT.md). Sobkichu is not archived. |
| Type-based dashboards (commerce, service, education, healthcare, organization) | TESTED | `0f380e9`, Flutter analyze + tests green from `a437016` onward. |
| LMS backend (courses, lessons, enrollment, progress) | TESTED | `a437016`/`c2e59eb`; unit + PostgreSQL integration tests green in Backend API CI run 51137540486. Paid enrollment answers `payment_required` (no gateway). |
| Fee-based programs with academic fees; supplier payables | TESTED | `c2e59eb`, wording fix `84cea2a` (academic fee, not installment). |
| Google sign-in backend (ID token verified with Google keys, linked by `sub`) | TESTED | `7c060e2`; Backend API CI run 51140183943. Disabled (`not_configured`) until `GOOGLE_CLIENT_IDS` is set. |
| Organizations and memberships (one account, many roles, join code → pending → owner/admin approval) | TESTED | `7c060e2`; unit + PostgreSQL integration tests in run 51140183943. |
| App: phone OTP and Google sign-in, account, LMS screens, organizations, join and approvals | TESTED | `56c2309`–`4c136db`; analyze + widget tests green in run 51142385046. Google button hidden unless built with `SONGJOG_GOOGLE_SERVER_CLIENT_ID` and `SONGJOG_API_BASE_URL`. |
| School: notices, class routine, exams with GPA/merit, marksheets, certificates | TESTED | `42a418f`; analyze + tests green in run 51143773078. SQLite v5. |
| Clinic: prescriptions, medicine store, dispensing billed to the patient | TESTED | `8aa3422`; analyze + tests green in run 51145586372. SQLite v6. |
| Shop: quick sale (POS), receipts, product stock | TESTED | `64de6f6`–`911b0cb`; analyze + all widget/unit tests, debug APK and release-boundary checks green in run 51148495363. SQLite v7. |
| "Other": owner-picked modules for the dashboard | TESTED | `6446204`–`911b0cb`; run 51148495363. |
| Fixed signing key for CI builds (owner's keystore in GitHub secrets) | TESTED | `b39856b`; dispatch run 51161275910: APK signed with SHA-1 58:23:94:…:7D:7D, matching the owner's Android OAuth client. |
| Seller NID review by platform admins (manual, owner's choice) | TESTED | `7204490`, `a8cde07`; migration 006, admins from `PLATFORM_ADMIN_USER_IDS`; unit + PostgreSQL integration tests green in Backend API CI run 51168104564. No admin screen in the app yet. |
| LMS lesson file links; YouTube lessons play in the app with Songjog controls | TESTED | `c17bba0` (migration 007, run 51168104564), `a731f99` (Flutter CI run 51166197222). Files live on Google Drive for now (owner's choice). |
| Order lists and status changes after checkout (customer and merchant) | TESTED | `f9febc2`, `643f8fb`; pure transition rules + PostgreSQL lifecycle test in Backend API CI run 51172015248. No app screen yet. |
| One accounts engine and report for every workspace (expense heads; month, quarter, half year, year, July–June fiscal year) | TESTED | `e024ff2`–`2e66aaf`; Flutter CI run 51176608136. SQLite v8. |
| Staff, attendance and pay for every workspace (pay recorded as salary expenses) | TESTED | `3efec14`, `b5fbc15`; Flutter CI run 51176608136. SQLite v9. Staff sign-in and permissions on the counter phone are below. |
| Public page for every organization (owner edits and publishes; visitors search, call, WhatsApp, email, map) | TESTED | Server `997d344`, `45b9aaf` (migration 008; Backend API CI run on `33128ab` green). App `2fc6dd5`, `8f42c0a`: Flutter CI run 51262854142. Products, offers and gallery are on the phone's own page (below); reviews need the server. |
| Test server on Google Cloud's free e2-micro (owner's choice) | TESTED (stack only) | `09f5a50`, `33128ab`: `backend/deploy` (PostGIS, Redis, API, Caddy HTTPS on `<ip>.sslip.io`, tracked migrations, `/health`). Deploy smoke test run 51180140031 green. Not running yet: billing and the machine are the owner's steps. |
| Designed documents: certificates, money and sale receipts (roll 58/80 mm, half A4, A4), marksheets, prescriptions; the organization's own style (layout, colour, logo, signatory, lines); PDF or picture | TESTED | Flutter CI green from run 51298894449; screen tour pictures reviewed. Replaces the HTML pages. |
| Account and app settings, sign out, app lock with the phone's screen lock, renaming any term, change log for every record, editing everywhere except completed money entries | TESTED | Flutter CI runs 51298894449–51304295439. SQLite v12. |
| Shop: returns against a sale (credit or refund), loyalty points with a customer at the counter | TESTED | Flutter CI runs 51304295439, 51306676060. SQLite v13. |
| The organization's own page kept on the phone (offers, products or courses, photos), shared as a picture | TESTED | Flutter CI run 51311190954. Goes online only when the server runs. |
| Staff accounts on the counter phone: owner PIN, staff PINs (salted hashes), roles, ticked permissions; staff never edit saved records | TESTED | Flutter CI run 51311190954. Local to the phone; online staff sign-in waits for the server. |
| Nonprofit and association tools: donations with receipts, projects, beneficiaries, meetings and minutes, committee, elections, events, member card, dues reminder | TESTED | Flutter CI run 51314682499; screen tour run 51316891743. SQLite v14. |
| Uniform dashboard tiles; dues collection with money receipt; expense, purchase and salary papers | TESTED | Flutter CI run 51331754552. |
| Education: Institute type; classes with seats, class teacher, room and subjects; exams start from class subjects; whole-class result sheet; admit cards; student ID card; move a class up; course seat limit on admission | IN_CI | Commits `c067fbd` to `b60ac5e`; widget tests in `academic_screens_test.dart`. |
| Learning on the phone: courses, reading/video/file/quiz lessons, learner progress, quizzes, completion certificate | IN_CI | `9baef32`; online publishing still needs the server. |
| Hospital beds (bed map, admit, discharge with bed rent to dues) and ambulance trips | IN_CI | `f01bb51`; widget tests in `clinic_screens_test.dart`. |
| Several organizations on one phone, leave the open one; signature image on printed pages; every institution arranges its dashboard parts | IN_CI | `c067fbd`, `94422bc`. Dashboard picks now live in each organization's own database. |
| Online marketplace client, shared payment layer (sandbox) | NOT_STARTED | Backend catalog/order/payment-webhook modules exist from Sobkichu; no gateway adapter. Live merchant keys are never used. |

Member-facing dashboards (for example a student's view of an institute) are not built: the server holds memberships, but institution records still live on the owner's device.
