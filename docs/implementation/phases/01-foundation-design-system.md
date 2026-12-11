# Phase 01 — Core foundation and premium design system

**Status:** NOT_STARTED; planning document, not evidence of implementation or test success. Scope and dependencies follow [master plan](../MASTER_IMPLEMENTATION_PLAN.md) and [tracker](../PHASE_TRACKER.md).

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
No phase work, tests, device verification or acceptance recorded under this directive. All implementation tasks above remain.

## Known issues and next-phase dependencies
See [known issues](../KNOWN_ISSUES.md). Identity/workspace UI builds on these shared primitives.
