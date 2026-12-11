# Songjog Roadmap

> **Planning context:** This is an earlier Owner Edition roadmap, not a current implementation or release-status report. The expanded transformation scope and dependency-aware sequencing are documented in [the master implementation plan](implementation/MASTER_IMPLEMENTATION_PLAN.md); the initial documentation gate is complete, not the product implementation. Existing acceptance and security requirements remain applicable unless explicitly superseded.

Songjog is the canonical product identity. HisabKitab is retained only as historical migration terminology.

## Phase 0 — Foundation

- product specification
- UX/motion system
- architecture
- configurable organization types
- data model
- security model
- CI/toolchain policy
- repository conventions

**Exit gate:** documentation reviewed and implementation boundaries agreed.

## Phase 1 — Usable owner MVP

- welcome/login/create account
- organization setup
- configurable organization type
- dashboard shell
- people/relationships
- products/services
- sales/service transactions
- expenses
- payments
- ledgers
- basic reports
- receipt generation
- local persistence
- mandatory user-data export
- mandatory diagnostic export

**Exit gate:** a user can run a basic operational day without paper for core workflows.

## Phase 2 — Inventory & documents

- barcode scanning
- purchase workflow
- stock movement
- low-stock alerts
- invoice/receipt templates
- statements
- quotation
- returns
- document sharing/printing

## Phase 3 — Cloud and team

- authenticated cloud sync
- backup/restore
- multi-device support
- staff/team roles
- audit trail
- notification system

## Phase 4 — Domain modules

- education/training workflows
- student/guardian relationships
- notices, results, certificates, testimonials, custom documents
- healthcare workflows including beds, patients, ambulance, billing, receipts, and operational records

## Phase 5 — Business intelligence

- richer reports
- trend comparisons
- profitability
- business health dashboard
- scheduled summaries

## Phase 6 — AI assistance

- Bangla voice entry
- natural-language reports
- AI-assisted reminders and descriptions
- anomaly explanations

AI remains assistive; deterministic records remain authoritative.

## Phase 7 — Commercial scale

- subscriptions
- premium feature gating
- organization plans
- onboarding experiments
- referral mechanisms
- support/feedback loop
- privacy and retention controls

## Release strategy

Do not wait for every advanced module before shipping. Each phase should produce a genuinely useful product increment with explicit acceptance tests.
