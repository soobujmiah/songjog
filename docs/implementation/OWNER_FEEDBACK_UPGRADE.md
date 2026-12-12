# Owner feedback upgrade milestone

**Status: IN_PROGRESS.** Scope is driven by the user's Android test feedback; this is not product acceptance or a production release. The supplied diagnostic export shows a debug build (0.2.5+1), startup and one successful transaction event, with no recorded transaction error. It does not prove why the reported expense issue occurred. Do not commit the user's diagnostic file or its device details.

## Research and comparison (2026-12-12)

- [QuickBooks mobile dashboard](https://quickbooks.intuit.com/learn-support/en-us/help-article/product-setup/business-dashboard-details-quickbooks-online-app/L46DORrt9_US_en_US) provides profit/loss, expense periods/categories, open/overdue invoices, balances and customer creation. Songjog currently has today's sales/expenses, a limited gross-profit calculation and dues, not a complete ledger, aging, cash position or category reporting.
- [TrulySmall accessibility settings](https://help.trulysmall.com/en/articles/14856003-accessibility) describes system/light/dark selection and immediate application. Songjog currently lacks a theme selector and has hard-coded light/green styling; implement and verify theme persistence and screen contrast rather than claiming it exists.
- [Microsoft Dynamics asynchronous customers](https://learn.microsoft.com/en-us/dynamics365/commerce/async-customer-mode) distinguishes offline/pending sync from server identity. Songjog has manual local customer records, but no authenticated shared customer identity, safe automatic association, deduplication, consent or sync. Do not invent auto-created customers or claim cross-user functionality.

## Sequenced work and gates

1. **Expense and dashboard correctness:** reproduce through widget and real SQLite tests; expense payment is internally consistent, costs missing are explicitly unknown, receivables exclude purchases, and date boundary behavior matches stores. Historical expense rows are preserved; no silent data correction. Current fractional quantities remain `double`; no exact-finance or full accounting claim.
2. **Appearance:** implement persisted system/light/dark selection and accessible black/white theme tokens, verify live changes, restart preference, both locales, typical routes, contrast and device behavior. Avoid forcing colors that become unreadable in dark mode.
3. **Dashboard:** clarify revenue, expenses, gross/net and receivables/payables periods; make only data-backed measures actionable. Later add verified expense categories, date filters and drill-downs, then inventory and alerts as their underlying models are implemented. Never label gross profit net profit or conflate inventory purchases with expenses.
4. **Settings:** group working preferences, workspace/profile, privacy, support/export and data management; only expose backed operations. Backups, restore, roles, notifications and sync must not be presented as working until implemented and tested. Existing support report is an optional reviewed summary; detailed exports can contain private text.
5. **Onboarding taxonomy:** retain existing enum names and historical data; design business/institution and appropriate education, service, nonprofit or other choices and nested categories without misleading users that account identity or vertical features are complete. Support custom/other categories and validate subtype according to kind, with a safe reversible migration and Bangla/English labels/tests. Taxonomy and any schema change require audit and migration tests; no data reset.
6. **Customer lifecycle:** specify explicit customer selection/manual creation in transactions, informed consent, duplicate resolution, stable IDs and atomic local writes first. Future automatic service-to-customer linkage requires verified account identity, server-side authorization, tenant isolation, pending-sync states, privacy/consent and idempotency. This functionality is not currently implemented.

## Verification

Record CI commands/commits and actual results, then ask for Android tests at a useful milestone. User feedback and one debug diagnostic report do not establish device qualification or payment/ledger correctness. No changes to historic transactions without explicit migration and recovery strategy.

### Implementation notes (pending CI)

Expense/dashboard change committed `4cbc01d`: Flutter analysis passed in CI `48944540013`; tests found an older localization assertion still expecting the misleading Net profit label. That assertion has been corrected in the next change and requires a fresh run. Theme implementation adds system/light/dark settings with immediate theme change and persisted device preference; monochrome Material color schemes provide the shared foundation. No historical financial records were changed. These additions still require CI and real-device verification, and individual screens with hard-coded colors require further audit.

### CI and category follow-up

CI `48944731985` on `8c2e02b` passed Flutter analysis/tests, debug APK and release-variant structural check. This includes the expense and summary regression tests and two-language appearance selector tests. Actual Android behavior, financial correctness for fractional quantities, historic inconsistent expenses and a full bookkeeping model remain unverified/open.

The next change keeps the two existing top-level workspace kinds for compatibility with existing records but makes the selectable categories depend on the selected kind, expanding business and institution choices and allowing custom subtype for Other. This is classification only, not implementation of LMS, nonprofit or healthcare workflows. Existing enum values/schema are retained and no rows are rewritten; newly introduced category values will not be understood by older app builds, so downgrading after choosing one is not safe without an explicit compatibility strategy. The proposed changes need CI and device tests. Receivables are changed to all-time sale receivables rather than only today's sales; today's sales/expense/gross profit remain bounded from local midnight.

CI `48945345004` on `1ae2ebb` passed Flutter analysis/tests, debug APK and release structural boundary, including category selection and SQLite reopen tests. The category labels represent classification only; an older app may not understand newly saved enum names. Device behavior remains unverified.

A follow-up makes dashboard data load failures explicit and retryable instead of leaving an indefinite spinner, disabling sale entry on that error screen without clearing data. It also adds tests for prior-day receivables and retry; verification for that follow-up is pending. Summary currently loads transactions into memory and is not qualified for large datasets.

CI `48945890536` on `f3b1acd` passed Flutter analysis/unit/widget tests, debug APK and release-variant structural boundary; repo-contract and knowledge-sync passed. This covers dashboard retry and prior-day receivables as well as the preceding feedback changes. It does not verify Android device behavior, full accounting, complete settings/dashboard, automatic customer identity, or safe rollback to older binaries.

CI `48946527852` on `1c3d104` also passed Flutter analysis/tests, debug APK, release structural boundary, repo-contract and knowledge sync. The Android user has not yet reported testing this build. The next-session handoff is in [SESSION_HANDOFF.md](SESSION_HANDOFF.md).
