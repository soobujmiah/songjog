# Master directive traceability — working matrix

Status: IN_PROGRESS. Each row references planned architecture and acceptance work; it is not a claim that functionality exists. More detailed scenario and test-case mapping remains required before the documentation gate is complete.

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
| Governance, documentation, progress | [master plan](MASTER_IMPLEMENTATION_PLAN.md), [tracker](PHASE_TRACKER.md), [review](DOCUMENTATION_REVIEW.md), [phases](phases/) | 0–10 | Gate in progress; documentation drafts and historical evidence are not implemented/tested features. |

Detailed inventory of every requested educational subfeature, business type, communication path, phase evidence and owner decision must be reviewed against source and linked acceptance tests; this matrix does not substitute for that work.

## Explicit unresolved gate dependencies

- Turn the education/commerce/account checklists in [requirements](PRODUCT_REQUIREMENTS.md) into individual testable stories tied to owning modules and phase documents, including negative authorization paths.
- Choose and record a safe exact quantity and legacy migration approach; document unknowns and hold destructive changes. See [decision alternatives](ARCHITECTURE_DECISIONS.md).
- Specify an action-by-resource permission matrix and tenant-scoped API/query contract, including cross-tenant sharing; decisions on providers and jurisdiction may remain owner blockers, not fabricated decisions.
- Add concrete numbers and environment-specific verification to phase acceptance criteria; distinguish automated, current-device and release evidence.
- Complete remaining old-document review and verify historical claims against their actual commits before calling the documentation consistent.
