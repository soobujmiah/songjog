# Master implementation plan — reviewed initial baseline

Status: initial documentation and consistency review completed 2026-12-11; product implementation has not started. This is a design baseline, not a claim of product completion. The [tracker](PHASE_TRACKER.md) records evidence and the current handoff. Owner-dependent choices and release blockers remain explicit in the [review](DOCUMENTATION_REVIEW.md).

## Order and safeguards

1. Complete repository and GitHub audit; map existing code, migrations, tests, documentation and open work to requirements. Identify contradictions and verify source claims.
2. Complete the required domain, security, synchronization, testing and release documents and one evidence-based document per phase. Record unresolved decisions and alternatives; reconcile older canonical documents, including overlapping PR #13, without merging unverified work.
3. Review all twelve documentation-gate criteria in the preliminary directive. Report findings, owner decisions and first tasks; only then mark initial documentation complete. Do not mark planned features implemented or tested.
4. Deliver small, testable vertical slices. Preserve v1–v3 local data, introduce safe migrations, and document every phase's scope, tests, evidence, risks and remaining tasks. Use status labels precisely.
5. Introduce a trusted server authorization and tenant boundary before any connected multi-user phase can ship; phase 9 completes expanded backend/sync/commercial work. This resolves a dependency issue in the requested sequence without implying that backend security can be postponed until the end.
6. Run relevant format, analysis, unit, widget, integration, migration, financial and security tests after changes. Device and release evidence require appropriate environments and separate gates. Android APK/AAB builds are GitHub Actions-only per repository instructions.

## Priority after gate (subject to completed audit)

First close and verify the critical exported Android test-intent path; then validate and address potential loss of durability on SQLite open failure; specify and test exact quantities, safe legacy migration, immutable financial posting and reporting correctness. Design the design system and localization alongside these foundational risks. Sequence identity and authorization early enough to protect connected workflows. These are planned tasks, not completed fixes; the prioritized first slice appears below.

## Release boundary

No production readiness, payment-provider integration, cross-device sync, real-time support or tenant security claim is valid without working implementation and appropriate tests, security review, operational readiness and release evidence. Owner approval is required for paid infrastructure, deployments and destructive or irreversible operations. Current Owner Edition plans remain context; their release sequencing versus the expanded master vision must be explicitly reconciled.

## Document map and phase plan

- **Baseline:** [audit](REPOSITORY_AUDIT.md), [product requirements](PRODUCT_REQUIREMENTS.md), [traceability](REQUIREMENTS_TRACEABILITY.md), [tracker](PHASE_TRACKER.md), [known issues](KNOWN_ISSUES.md) and [review](DOCUMENTATION_REVIEW.md).
- **Architecture:** [system](SYSTEM_ARCHITECTURE.md), [decisions and ADRs](ARCHITECTURE_DECISIONS.md), [data](DATABASE_AND_DATA_MODEL.md), [identity](IDENTITY_AND_ACCESS_CONTROL.md), [tenancy](MULTI_TENANT_ARCHITECTURE.md), [finance](BUSINESS_AND_FINANCIAL_ARCHITECTURE.md), [CRM](CRM_AND_RELATIONSHIP_ARCHITECTURE.md), [education and LMS](EDUCATION_AND_LMS_ARCHITECTURE.md), [commerce](MARKETPLACE_AND_COMMERCE_ARCHITECTURE.md), [UX](UI_UX_AND_DESIGN_SYSTEM.md), [security](SECURITY_AND_PRIVACY_PLAN.md) and [backend/sync](BACKEND_AND_SYNCHRONIZATION_PLAN.md).
- **Validation and release:** [testing](TESTING_AND_QUALITY_STRATEGY.md), [production](PRODUCTION_AND_RELEASE_STRATEGY.md) and the existing [release gates](../RELEASE_GATES.md).
- **Phases:** [0 audit](phases/00-repository-audit.md), [1 foundation](phases/01-foundation-design-system.md), [2 identity](phases/02-identity-workspaces.md), [3 finance](phases/03-business-finance.md), [4 CRM](phases/04-universal-crm.md), [5 education](phases/05-education-lms.md), [6 commerce](phases/06-marketplace-commerce.md), [7 communication](phases/07-communication.md), [8 advanced](phases/08-advanced-modules.md), [9 backend/sync/commercial](phases/09-backend-sync-commercial.md), [10 quality/release](phases/10-quality-release.md).

## First implementation slice after the gate

1. Add a release-variant regression test or testable native boundary for explicit launcher intents and native channel registration. Demonstrate that `seed_profile`/`seed_sale` cannot mutate release data and debug-only code is unavailable in release; use synthetic fixtures only.
2. Move seeding and test controls to a debug-only native source set or equivalently fail closed on the native side; do not rely on the Dart `kDebugMode` check. Preserve regular app launch and do not perform a destructive data reset. Verify the merged release manifest and build via CI. A suitable release signing configuration/device is a separate blocker for full device verification.
3. Add injected SQLite-open failure tests and design a visible non-destructive recovery state; do not tell users that in-memory-only writes are durable. Follow with receipt correctness and localization regression tests, then exact-finance and migration design/test work.
4. Update Phase 1 evidence and tracker after each change; run `flutter analyze`, `flutter test`, relevant security/integration tests and authorized CI builds. Do not claim device verification without an actual matching build/device test.
