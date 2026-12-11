# Master implementation plan — draft

Status: IN_PROGRESS. Documentation-first gate is open. This plan is not authorization to skip the audit or to claim product completion. The [tracker](PHASE_TRACKER.md) records evidence and the current handoff; [requirements](PRODUCT_REQUIREMENTS.md), [system architecture](SYSTEM_ARCHITECTURE.md), [data model](DATABASE_AND_DATA_MODEL.md), [access control](IDENTITY_AND_ACCESS_CONTROL.md) and [finance](BUSINESS_AND_FINANCIAL_ARCHITECTURE.md) are incomplete drafts awaiting reconciliation and review.

## Order and safeguards

1. Complete repository and GitHub audit; map existing code, migrations, tests, documentation and open work to requirements. Identify contradictions and verify source claims.
2. Complete the required domain, security, synchronization, testing and release documents and one evidence-based document per phase. Record unresolved decisions and alternatives; reconcile older canonical documents, including overlapping PR #13, without merging unverified work.
3. Review all twelve documentation-gate criteria in the preliminary directive. Report findings, owner decisions and first tasks; only then mark initial documentation complete. Do not mark planned features implemented or tested.
4. Deliver small, testable vertical slices. Preserve v1–v3 local data, introduce safe migrations, and document every phase's scope, tests, evidence, risks and remaining tasks. Use status labels precisely.
5. Introduce a trusted server authorization and tenant boundary before any connected multi-user phase can ship; phase 9 completes expanded backend/sync/commercial work. This resolves a dependency issue in the requested sequence without implying that backend security can be postponed until the end.
6. Run relevant format, analysis, unit, widget, integration, migration, financial and security tests after changes. Device and release evidence require appropriate environments and separate gates. Android APK/AAB builds are GitHub Actions-only per repository instructions.

## Priority after gate (subject to completed audit)

First close and verify the critical exported Android test-intent path; then validate and address potential loss of durability on SQLite open failure; specify and test exact quantities, safe legacy migration, immutable financial posting and reporting correctness. Design the design system and localization alongside these foundational risks. Sequence identity and authorization early enough to protect connected workflows. These are candidate tasks, not completed fixes; a final prioritized task list follows the documentation review.

## Release boundary

No production readiness, payment-provider integration, cross-device sync, real-time support or tenant security claim is valid without working implementation and appropriate tests, security review, operational readiness and release evidence. Owner approval is required for paid infrastructure, deployments and destructive or irreversible operations. Current Owner Edition plans remain context; their release sequencing versus the expanded master vision must be explicitly reconciled.
