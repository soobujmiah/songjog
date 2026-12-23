# Architecture

## The app (`apps/android`)

Flutter 3.47 (Dart 3.8+), Android first. Layers inside `lib/`:

| Layer | Holds |
|---|---|
| `domain/` | Plain Dart models and rules: money, fees and payment heads, class setup, exams and grades, ward and beds, personal book, member pass, document style, workspace profiles |
| `application/` | Use cases: onboarding, sales, staff access, member pass building |
| `data/` | SQLite stores and repositories, the change log, settings, export and sharing adapters |
| `presentation/` | Screens by area (`pos`, `academic`, `clinic`, `org`, `lms`, `personal`, `member`, `documents`, `settings`, `welcome`, `workspace`) |
| `l10n/` | Bangla and English text |
| `app/` | `AppServices`, the composition root that wires stores to screens; theme |

### Organization types

`BusinessType` lists every type. `WorkspaceProfileRegistry.forType` maps each one to exactly one dashboard family (commerce, service, education, healthcare, organization, custom) and its modules, in an exhaustive switch, so a new type cannot compile without a dashboard. `WorkspaceShell` opens the right home: the sales dashboard, the institution dashboard, the personal wallet (`personal`) or the member home (`member`).

### Where data lives

- Each organization has its own SQLite database on the phone (schema version 14). A directory of organizations lets one phone hold several and switch between them.
- Operational records (sales, stock, people, fees, attendance, exams, notices, routine, appointments, prescriptions, organization records) have their own tables.
- Settings and smaller lists (class setup, courses and progress, beds and admissions, payment heads and prices, holidays, signatories, personal book, member passes) are kept as versioned JSON in the organization's key-value settings table through `services.keyValues`. Each model has its own `encode`/`decode` that turns damaged data away instead of failing.
- Every add, edit, archive and removal goes through the change recorder into the change log, with the fields before and after.

### Money

Amounts are whole poisha (`int`). Text input is parsed by `takaToMinor`, and no floating point touches money. A finished money entry is never edited or deleted; refunds and corrections are new entries.

### Documents

Printed pages are Flutter widgets drawn at paper size (A4, half A4, receipt roll, ID card), then saved as PNG or as a PDF holding the picture, so Bangla prints exactly as on screen. `DocumentContext` carries the organization's profile and `DocumentStyle` (template, colour, logo, signatories, signature spots). `DocumentSignatures` picks the chosen signer for each spot or leaves a blank line.

### Ready for the server

The server is paused until paid hosting. The app is built so that it can be connected without changing screens:

- **Member pass:** `MemberPass` is a versioned record (`songjog.member_pass`, version 1) of what an organization shares with one person. Today it travels as a file; later the same record comes from the server after joining with a code.
- **Repositories** are interfaces (`InstitutionRepository`, `AcademicRepository` and others) with in-memory and SQLite implementations, so a synced implementation can replace them.
- **Payments, SMS and Google sign-in** have places in the app but call nothing until the server and the owner's sandbox keys exist; the app says they are not available yet.

## The server (`backend/`)

NestJS 11 modular monolith on PostgreSQL 16 with PostGIS, imported from Sobkichu with its history kept there. It has identity (phone OTP, sessions, roles), organizations, catalog, orders, payment settlement through a licensed aggregator, a notification outbox and an LMS module, with its own CI. It is not deployed. See [`backend/README.md`](../backend/README.md) and [ADR 0004](adr/0004-unified-platform-sobkichu-consolidation.md).
