# Owner Edition MVP — Acceptance Contract

**Milestone:** Earlier Android-first Owner Edition commercial release target; expanded ecosystem roadmap and dependency sequence are documented in [the master plan](implementation/MASTER_IMPLEMENTATION_PLAN.md). This contract remains applicable to its owner workflows and does not limit the broader product vision.
**Scope:** One owner/admin can run an ordinary small business without a parallel paper ledger or another bookkeeping app.

## Current source boundary — 2026-12-11

The flows below are requirements, not an inventory of shipped workflows. The local app has pieces of onboarding, catalog, manual sale, purchase/expense, customer list, dashboard, sharing and export, but the following acceptance flows are not complete end-to-end. CI or a dated device observation of an isolated component does not complete a flow.

| Flow | Observed boundary / blocker |
|---|---|
| 1–2 | Welcome and local workspace setup exist; login and tour are disabled, and no central account is established. |
| 3–4 | Product entry exists, but manual sale entry does not select a saved product or snapshot its configured cost. |
| 5–6 | No complete service-recipient or later customer-payment flow was established; sale entry does not attach a customer. |
| 7–8 | Expense/purchase and customer screens exist; the supplier ledger and verified full payment/balance workflow remain missing. |
| 9 | No controlled linked return/refund workflow was established; same-ID storage writes replace records. |
| 10 | Text sharing exists; selected-record preview has passing widget tests but no current device qualification; no complete document engine is established. |
| 11–13 | A local summary exists, but cost/quantity/report semantics have known issues; full reporting and daily close are not established. |
| 14 | Local JSON export omits customers/products; authenticated backup, restore and cross-device sync are not established. |

### Detailed flow reconciliation (PR #13)

This incorporates the substance of the source audit proposed in [PR #13](https://github.com/soobujmiah/songjog/pull/13), cross-checked against this branch. A partial component is not a complete acceptance flow; statuses below do not claim current-device verification.

| Flow | Current path / limitation |
|---|---|
| 1. First launch, tour and authentication | Partial: welcome exists; login and tour are disabled. |
| 2. Account and workspace | Partial: creates a local workspace, not a central authenticated account. |
| 3. Product/service setup | Partial: product entry with optional cost exists; no distinct service setup or linked sale selection. |
| 4. Fast sale | Partial: manual lines, payment and local save exist; no saved catalog selection or posted cost snapshot from catalog. |
| 5. Service/agent transaction | No complete path: no dedicated entry for recipient and external reference. |
| 6. Customer payment | No complete path: no user-facing later-payment flow that updates a customer's balance. |
| 7. Expense | Partial: expense/purchase entry exists; complete financial/reporting behavior lacks required verification. |
| 8. Customer/supplier ledger | No complete path: local customer views exist but sale entry cannot attach a customer; no supplier ledger. |
| 9. Return/refund | No complete linked reversal workflow; current same-ID persistence can overwrite. |
| 10. Receipt/invoice | No complete path: the text sheet receives an empty record from details; numbering, PDF and print are absent. |
| 11. Dashboard | Partial: local summary exists but the specified cost/profit/cash and linked transaction flows are incomplete. |
| 12. Reports | No complete daily/monthly/yearly/custom reporting flow; raw export is not a report. |
| 13. Closing | No expected-versus-actual cash closing workflow. |
| 14. Backup/sync | No authenticated cross-device backup/restore; current local export omits customers and products. |

See [repository audit](implementation/REPOSITORY_AUDIT.md), [known issues](implementation/KNOWN_ISSUES.md), [release gates](RELEASE_GATES.md) and [PR #13](https://github.com/soobujmiah/songjog/pull/13). Production release remains blocked, including by the not-yet-verified native test-intent mitigation.

## P0 release flows

1. First launch → welcome/tour → optional skip → authentication.
2. Sign in/create account → create business → choose business type → minimal setup → dashboard.
3. Create product/service → optionally configure private cost and selling price → save.
4. Fast sale → select product/service → quantity/amount → complete.
5. Service/agent transaction → select service → transaction amount → optional customer/contact/reference → complete.
6. Customer payment → record amount and method → automatically update due/balance.
7. Expense → quick entry → update business result/cash.
8. Customer/supplier ledger → view balance and history.
9. Returns/refunds → reference original transaction → controlled reversal/adjustment.
10. Receipt/invoice → generate appropriate document → preview → share/print/save.
11. Dashboard → today's activity, sales/service value, gross profit where cost is known, expenses, receivables, cash summary.
12. Reports → daily/monthly/yearly/custom range with product/service/commission breakdown.
13. Closing → expected cash → actual cash → variance → close day.
14. Backup/sync → authenticated business data persists beyond the device.

## Mandatory vs optional input

A normal transaction must require only the minimum information needed for a valid record. Customer identity, mobile number, external reference, note, discount, and other enrichment fields must remain optional unless a specific business rule makes one necessary.

The UI must use progressive disclosure. Advanced fields live behind `More details` rather than blocking the fast path.

## Financial invariants

- Selling price is customer-facing.
- Actual cost/cost basis is private.
- Profit/margin is derived and private.
- Historical posted transactions retain the cost basis used for their calculation.
- Returns/refunds affect the original financial meaning and remain auditable.
- Financial calculations are deterministic and use precise money representation.
- Posted records are not silently hard-deleted.

## Document invariants

Every posted transaction receives a stable unique identifier. The document type is selected from transaction/business context, for example receipt, invoice, service receipt, job card, quotation, or delivery document.

Customer-facing documents must never reveal private cost, internal margin, or confidential business notes.

## Business coverage for first release

The configuration must cover at minimum:

- general/grocery retail
- super shop
- pharmacy
- garments/fashion
- electronics/mobile
- hardware/building materials
- cosmetics
- furniture
- restaurant/cafe
- wholesale
- distributor
- service business
- online/F-commerce seller
- freelancer/professional
- MFS/recharge/Flexiload/local digital service shop
- computer service/printing/photocopy/scan/typing/online service center
- other configurable business

The release does not need a unique screen for every category. It needs a shared transaction engine with category-specific defaults and recommendations.

## Deferred

Staff accounts/roles, public storefront/customer accounts, advanced collaboration, official MFS integrations, AI assistant, and broad accounting/tax features are deferred until Owner Edition usage validates them.

## Release quality bar

The app is not ready for commercial handoff if the fast sale path is slow or confusing, if private cost can leak into customer/public documents, if a normal business cannot record its daily transactions without external paper/software, or if a sync retry can duplicate a financial transaction.
