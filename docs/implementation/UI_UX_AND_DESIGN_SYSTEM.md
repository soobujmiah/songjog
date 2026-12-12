# UI/UX and design system — initial baseline

Current `main.dart` uses a green seeded Material 3 light theme; individual screens use literal colors and per-screen formatting. `AppText` supplies Bengali and English maps but reachable literal text and locale propagation gaps exist. Existing `../UX_SYSTEM.md`, `../OWNER_EDITION_UX_SPEC.md` and `../LOCALIZATION_POLICY.md` remain useful inputs; source is authoritative for current behavior.

Target a distinctive black-and-white token system with semantic foreground/background, focus, border, feedback and chart tokens; accessible contrast and non-color status indicators take priority over strict monochrome. Supply light, dark and system selection, typography that renders Bangla legibly, spacing, size, radii, motion and elevation scales. Reusable buttons, input validation, navigation, dialogs, sheets, cards and explicit loading/empty/error/success states must use tokens. Respect reduced motion, screen readers, focus order, keyboard use, touch targets and text scaling. Adapt layouts to narrow phones, tablets and landscape, without truncating forms or five fixed actions in one row.

Localize all app-owned labels, semantics and generated documents; preserve user-entered data. Test both language catalogs and rendered screens, including numbers/currency/dates, persistent immediate switching and long strings. Contextual navigation, workspace selection and role switching are presentation of server-authorized capabilities, never enforcement. Avoid changing working screens en masse before baseline tests and documented component migration.

Acceptance: representative screens exercise tokens and states, both themes/locales, accessibility semantics, large text, keyboard and multiple viewport sizes in widget tests plus available device evidence. No visual or accessibility qualification is claimed by this plan.

## Design tokens and usage contract

Define semantic roles (`canvas`, `surface`, `textPrimary`, `textSecondary`, `border`, `focus`, `disabled`, `danger`, `success`) for light/dark themes, rather than embedding literal colors in screens. Black/white form the primary brand; accessible semantic feedback may use supplementary colors with icon/label so color is not the sole signal. Declare a font stack with verified Bangla glyph coverage and a type scale using system text scaling. Establish spacing increments, radii and touch-target minimums centrally; choose exact values from usability tests, not unsupported brand claims. Respect OS reduce-motion settings and focus visibility.

Reusable patterns include primary/secondary/destructive actions, validated fields with localized actionable errors, responsive list/detail, confirmation dialog, sheet, async loading, empty/error/retry and offline/pending-sync indicators. Screen readers receive localized semantics; error state does not expose exception strings or credentials. Settings selection updates all active navigation routes and persists without mutating user-entered data. A change in workspace/role redraws permitted navigation after authoritative access refresh; no hidden action is treated as authorization.

## Screen acceptance and rollout

Migrate welcome/onboarding, workspace, sale, settings and receipt incrementally with baseline widget tests. Verify 320dp-width phone, representative tablet/landscape, large system text, RTL-independent keyboard/focus behavior where applicable, both locales and all three theme settings. Verify no overflow, readable contrast, labeled actions and preserved input on validation/retry. Review Bangla copy with a fluent reviewer; catalog-key parity alone cannot verify translated UI. Device validation and visual approval must record the actual build, device and result.
