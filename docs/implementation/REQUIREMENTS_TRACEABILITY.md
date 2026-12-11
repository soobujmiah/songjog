# Master directive traceability — initial baseline

Status: initial documentation review completed. Each row references planned architecture and acceptance work; it is not a claim that functionality exists. Detailed test fixtures and acceptance evidence remain required during implementation.

| Directive scope | Architecture / plan | Phase | Source evidence and remaining acceptance work |
|---|---|---|---|
| One app, central account, multiple roles | [identity](IDENTITY_AND_ACCESS_CONTROL.md), [system](SYSTEM_ARCHITECTURE.md) | 2, 9 | Local onboarding is not an account; implement and test single identity, roles, sessions, recovery and multi-membership. |
| Business categories and adaptive operations | [requirements](PRODUCT_REQUIREMENTS.md), [UX](UI_UX_AND_DESIGN_SYSTEM.md) | 1, 3, 8 | Category enum/onboarding configuration is partial; build configurable capabilities and verify contextual behavior. |
| Institution operations, guardian access | [education](EDUCATION_AND_LMS_ARCHITECTURE.md), [relationships](CRM_AND_RELATIONSHIP_ARCHITECTURE.md) | 4–5 | Simple types exist, not end-to-end enrollment, staff, academic records or fee workflows. |
| LMS courses and progress | [education](EDUCATION_AND_LMS_ARCHITECTURE.md) | 5 | Design course publishing, permissioned media, paid/free access, assessment and completion with tests. |
| Marketplace, orders, returns, settlement | [commerce](MARKETPLACE_AND_COMMERCE_ARCHITECTURE.md), [finance](BUSINESS_AND_FINANCIAL_ARCHITECTURE.md) | 6, 9 | No provider or marketplace implementation verified; test seller isolation, payment callbacks and reconciliation. |
| CRM and shared identity | [relationships](CRM_AND_RELATIONSHIP_ARCHITECTURE.md) | 4 | Current customer storage is local only; verify explicit linking, consent and tenant privacy. |
| Workspaces, branches, authorization and tenant isolation | [tenancy](MULTI_TENANT_ARCHITECTURE.md), [identity](IDENTITY_AND_ACCESS_CONTROL.md) | 2, 8–9 | No tenant authorization established; test every private channel and resource scope. |
| Financial foundation and historical accuracy | [finance](BUSINESS_AND_FINANCIAL_ARCHITECTURE.md), [data](DATABASE_AND_DATA_MODEL.md) | 3, 5–6 | Price inputs are integer but quantity uses floating point; replacement and summary issues block guarantees. |
| Communication and notifications | [requirements](PRODUCT_REQUIREMENTS.md), [phase 7](phases/07-communication.md) | 7 | Define recipient authorization, preferences, consent and extension adapters; no live service claimed. |
| Visual system, responsive, localization and accessibility | [UX](UI_UX_AND_DESIGN_SYSTEM.md) | 1 | Current theme, locale literals and propagation need fixes and multi-viewport/semantic tests. |
| Local-first, backend, API, sync and recovery | [backend](BACKEND_AND_SYNCHRONIZATION_PLAN.md), [system](SYSTEM_ARCHITECTURE.md) | 2, 9 | Single local database, no verified sync; minimum trusted backend must precede connected release. |
| Privacy, exports, deletion and secure files | [security](SECURITY_AND_PRIVACY_PLAN.md), [data](DATABASE_AND_DATA_MODEL.md) | all, 9–10 | Current exports are incomplete and diagnostics are not guaranteed clean; require tests and owner/legal policies. |
| Commercial infrastructure | [requirements](PRODUCT_REQUIREMENTS.md), [backend](BACKEND_AND_SYNCHRONIZATION_PLAN.md), `../LICENSING_AND_ENTITLEMENT_SPEC.md` | 9 | Trusted entitlements and payment verification not established; never fake activation. |
| Quality, Android and release | [testing](TESTING_AND_QUALITY_STRATEGY.md), [release](PRODUCTION_AND_RELEASE_STRATEGY.md) | all, 10 | Critical exported test-intent risk and debug signing block release; no current Flutter/device validation. |
| Governance, documentation, progress | [master plan](MASTER_IMPLEMENTATION_PLAN.md), [tracker](PHASE_TRACKER.md), [review](DOCUMENTATION_REVIEW.md), [phases](phases/) | 0–10 | Documentation gate complete; design and historical evidence are not implemented/tested features. |

Detailed inventory of every requested educational subfeature, business type, communication path, phase evidence and owner decision must be reviewed against source and linked acceptance tests; this matrix does not substitute for that work.

## Implementation prerequisites and open decisions

- Turn the education/commerce/account checklists in [requirements](PRODUCT_REQUIREMENTS.md) into individual testable stories tied to owning modules and phase documents, including negative authorization paths.
- Choose and record a safe exact quantity and legacy migration approach; document unknowns and hold destructive changes. See [decision alternatives](ARCHITECTURE_DECISIONS.md).
- Specify an action-by-resource permission matrix and tenant-scoped API/query contract, including cross-tenant sharing; decisions on providers and jurisdiction may remain owner blockers, not fabricated decisions.
- Add concrete numbers and environment-specific verification to phase acceptance criteria; distinguish automated, current-device and release evidence.
- Continue reconciling any newly discovered old-document conflicts and verify historical claims against their actual commits before relying on them for a release.

## Capability-to-acceptance breakdown

A row is a planned scenario, not a completed feature. All protected scenarios additionally require active membership, tenant isolation, action/field authorization, audit where applicable and a denial-path test. Detailed expected amounts, data fixtures and state transitions must be added during implementation before calling the feature tested.

| Requirement | Phase and owning boundary | Minimum positive and negative evidence |
|---|---|---|
| Retail, wholesale, grocery, supermarket, online/ecommerce, restaurant, pharmacy, IT, repair, professional services, freelance/agency, manufacturing, distribution, construction, logistics, salon, other | 1/3/8: configurable capability registry and business workflows | Choose category and verify relevant labels/actions; changing category must not delete existing data or expose disabled privileged actions. |
| Organization/branch/department creation, settings, members and workspace switch | 2/8: organization and membership modules | Two organizations under one account; branch restrictions and tenant-negative access enforced server-side. |
| Invitation link, code, verified contact, approval, suspension and removal | 2: identity and access | Accept once as intended user; reject expired/replayed/mis-scoped invitation and suspended member. |
| Customer, client, supplier, employee, member, patient and partner relationships | 4: relationship module | Organization records remain separate across tenants even when linked to one user; test verification, consent and archival. |
| Products/services, inventory, prices, costs and invoices | 3: catalog, inventory and financial domain | Sale snapshots price/cost; customer-facing output excludes internal cost; inventory and posting commit atomically when configured. |
| Sales, purchases, expenses, receivables/payables, cash and partial payment | 3: finance | Reconcile a business workflow against expected balances and distinguish payable/receivable and gross/net. |
| Discount, return, refund and adjustment | 3/6: finance and commerce | Linked corrections preserve original history; prevent duplicates, over-refunds and unauthorized access. |
| Admission, enrollment, classes, sessions, departments and subjects | 5: education | A student may enroll in multiple organizations without cross-tenant access; staff access is assignment scoped. |
| Attendance, timetables, assignments, exams, results and grades | 5: education | Publish/correct authorized records; unassigned staff and unrelated students cannot view or change them. |
| Tuition/admission fees, balances, scholarship and discount | 5/3: education and finance | Fee assessment and partial allocations reconcile; unrelated guardian cannot see or pay against private student records. |
| Parent/guardian links, notices, transcripts, certificates and documents | 4/5/7: relationships, education and communication | Access only verified allowed dependents; signed/protected files and revocation tested. |
| LMS course creation, lessons, media, assessments, progress and completion | 5: LMS | Published enrollment and authorized media delivery; test revocation, private draft and completion criteria. |
| LMS paid/free course and notifications | 5/7/9: LMS, communication and entitlements | Grant free access by policy; paid access only on verified payment/entitlement; notify authorized recipient. |
| Seller registration/verification, store/profile and product/service listings | 6: seller and public projection | Authorized seller can publish; anonymous or rival caller cannot retrieve costs, private customer lists or reports. |
| Search/filter, offers, cart, checkout and order history | 6: commerce | Verify current price, stock and seller; buyer sees only own order, seller only theirs. |
| Order status/tracking, fulfillment hooks, returns/refunds and reviews | 6/7: commerce and communication | Enforce state transitions and authorized access, reject duplicate/invalid refund; no fake provider state. |
| Platform fees, seller revenue and settlement | 3/6/9: finance, commerce and provider adapter | Buyer charge, seller liability, fee, refund and settlement remain separately traceable and reconcile. |
| Notices, messages, support, invitations and system/payment/academic/order alerts | 7: communication | Delivery respects tenant, membership and preferences; payloads do not leak private record contents. |
| Free/paid plans, trial, seats, renewal/cancellation, upgrade/downgrade and licenses | 9: entitlements | Trusted service authorizes access and records transitions; expired organization retains permitted export/recovery. |
| Bangla/English, black/white light/dark/system, accessibility and responsiveness | 1: UI and localization | Both locales and themes with text scale, screen reader, keyboard, small/large/landscape and distinct loading/empty/error/success states. |
| Account recovery, sessions, audit, secure documents and anti-enumeration | 2/9/10: identity/security | Validate expired/revoked sessions, secure file authorization, uniform public responses and audited privileged actions. |
| Sync, conflict handling, backup/restore and observability | 9/10: backend/operations | Verify duplicate/retry behavior, conflicting edits, revoked actor, restore and operational alerting; do not label local export cloud backup. |
| Repository audit, documentation, tests and release | 0/10: governance and operations | Review gate and per-phase evidence complete; current CI/device/security evidence and approval required before release. |
