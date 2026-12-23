# Known issues and investigation queue

These are observations and risks, not a comprehensive defect list. See [repository audit](REPOSITORY_AUDIT.md) and [tracker](PHASE_TRACKER.md) for evidence and status.

| Priority | Observation | Required follow-up |
|---|---|---|
| Critical | No server-side multi-tenant authorization demonstrated in the inspected code. Local SQLite has no tenant key on its operational tables. | Design and test authenticated, server-enforced authorization and isolation before exposing multi-user features. |
| Critical | SQLite open failure previously fell back to volatile memory. Source now fails closed with a localized retry screen; Injected Flutter failure/retry tests passed CI on `c7b7b06`; a controlled file-backed migration-failure rollback test passed CI on `33f813a`; device recovery and other failure cases remain unverified. | Verify on device with real existing databases, corruption and failed upgrades; establish non-destructive recovery and backup/restore. |
| Critical | Monetary line totals multiply integer prices by binary floating-point quantities. | Specify exact quantity representation, rounding, migration and historical reconciliation; test edge cases. |
| High | Transaction persistence replaces records and line rows. | Design immutable posting, audit, reversals and migration; test duplicate IDs and atomicity. |
| High | Android release uses debug signing. | Configure authorized release signing and verify release artifacts via CI; do not publish debug-signed builds as production. |
| High | Existing owner-first release boundary and expanded master vision need reconciliation; PR #13 also changes release-claim documents. | Review conflicts and establish a canonical, evidence-based scope without merging unverified work. |
| Medium | Local Flutter/Dart toolchain unavailable on PATH; CI push trigger excludes `arena/*`. | Arrange supported validation, e.g. explicitly dispatched CI when appropriate, and record actual results. |
| Medium | External SKB context returned HTTP 403. | Restore authorized access; avoid inventing absent owner context. |

| High | Owner JSON export omits customers and products while containing private cost data. | Define complete, versioned export/restore and explicit sharing/retention rules; do not present current JSON as a full backup. |
| High | Diagnostic filtering is key-based; exception and message strings can contain sensitive values. | Threat-model persisted and exported logs; minimize and redact free text; add leakage tests. |
| High | Local summary now shares date filtering and unknown-cost handling between stores, with CI tests; it loads all transactions and still uses floating-point quantities. | Validate large datasets, accounting semantics and exact fractional quantities; test on device. |
| Medium | Customer deletion is a hard delete while transactions can retain unvalidated customer IDs. | Define historical identity and archival requirements; test deletes and balances. |
| Medium | Shared receipt previously included the unlocalized literal `cada`; source now uses a translated label; English/Bangla widget tests passed CI on `a528708`. | Audit all reachable text and add localization coverage. |
| Critical | Historical production activity handled `test_action` seed intents without a release/debug gate; source mitigation moves test controls to debug-only sources and removes intent dispatch. CI `48858898284` passed structural merged-manifest and unshrunk release DEX checks; runtime/device verification remains outstanding. | Block releases until release-variant explicit-intent/native-channel tests verify runtime isolation on device and the actual production artifact; structural checks alone are insufficient. |
| High | Transaction details previously constructed an empty record for the receipt sheet; source now passes the selected transaction and adds a widget regression that passed CI on `a528708`. | Validate actual share/device behavior; full invoice/PDF/print and financial accuracy remain incomplete. |
| High | Welcome labels local onboarding as account creation; login is disabled. | Clearly distinguish local workspace from actual identity; implement trusted identity without implying it already exists. |
| High | Sale entry cannot select saved products or customers and explicitly uses null cost. | Design linked catalog, immutable snapshots and customer/payment flows; avoid reporting unobserved cost as known profit. |
| Medium | Locale changes do not cause a root `setState`; product detail has untranslated labels. | Test immediate locale propagation and full reachable UI strings in both languages. |
| High | Dashboard now labels gross profit correctly and shows unknown if cost is missing; it does not implement net profit, cash position, payable aging or full accounting. | Implement and reconcile complete reports only once reliable underlying records exist. |
| High | Parallel `business_transaction.dart` models money as `double` and duplicates transaction concepts. | Do not adopt as financial authority; decide model convergence with exact amounts and safe migrations. |
| High | Institution records (people, fees, exams, prescriptions, stock) are local to the owner's device; members who join an organization online see only their membership, not its records. | Design server-side institution records and per-membership authorization before member dashboards. |
| High | Google-only accounts have no phone; mandatory SMS notifications fail clearly for them, so marketplace orders need a phone first. | Add phone verification to the account, or another notification channel, before orders from Google-only accounts. |
| High | The app keeps the session token in shared preferences. | Move to Android Keystore-backed storage before a connected release. |
| High | Payment gateways (bKash, Nagad, SSLCommerz), SMS gateway and NID verification are not integrated; paid LMS enrollment answers `payment_required`. | Sandbox adapters need the owner's sandbox credentials; live credentials need owner authorization. |
| Medium | Quick sale saves the sale and then takes stock in a second step; if the stock step fails, the sale stays and the failure is logged. | Move sale and stock into one transaction when the transaction store gains a shared unit of work. |
| Medium | Printed pages are drawn by the app and saved as a PDF holding one picture per page (text is not selectable); no Bluetooth receipt printer support. | Test printing on devices; add a Bluetooth printer path if owners need it. |
| Medium | `pubspec.lock` was not regenerated locally after adding `google_sign_in`, `local_auth` and `crypto`; CI resolves it with `flutter pub get`. | Commit an updated lock file from a supported toolchain. |
| Medium | Staff PINs on the counter phone are 4 to 6 digits, stored as salted SHA-256 hashes in the app's database; someone with the phone's files could try every PIN. Wrong tries wait 30 seconds after 5. | Treat the PIN as a counter lock, not account security; move staff sign-in to the server when it runs. |
| Medium | The organization's own page, photos and staff access live on one phone; they reach other phones only through a backup. | Sync them once the server runs. |
| Low | Courses, class setup, beds and ambulance trips are kept as JSON in the organization's settings table, not their own tables. | Move to tables if lists grow large (hundreds of courses or thousands of stays). |
| Low | Moving a patient to another bed charges the days in the old bed (any part of a day counts), so a same-day move charges one day in each bed. | Let the owner waive a day on the charge if needed. |
| Low | An "other" organization's dashboard pick saved by older test builds is not carried over; the picker asks again once. | None needed. |
| Low | The dues reminder opens the phone's messages app with a ready text; the owner sends it. No SMS gateway is used. | Add an SMS gateway with the owner's account when the server runs. |

The initial documentation audit is complete but release and security verification are not; absence from this table does not mean a capability is secure or functional.
