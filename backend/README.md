# Songjog platform backend (`backend/`)

This directory is the server side of Songjog (সংযোগ): the trusted backend that
Songjog's own plans require before any connected, multi-user workflow can ship
(see [backend and synchronization plan](../docs/implementation/BACKEND_AND_SYNCHRONIZATION_PLAN.md)
and [ADR 0004](../docs/adr/0004-unified-platform-sobkichu-consolidation.md)).

It was imported from the `soobujmiah/sobkichu` repository at commit
`ae6da7ca3ea193c42f4d98df3481b58d127dee65`. Provenance, what was and was not
imported, and every path change are recorded in
[IMPORT_PROVENANCE.md](IMPORT_PROVENANCE.md). The Sobkichu repository keeps its
full history; it is not developed in parallel.

## Layout

| Path | Purpose |
|---|---|
| [`api/`](api/README.md) | NestJS modular monolith: identity (phone OTP, sessions, roles, KYC), location, catalog, order, payment settlement, notification outbox, and the Songjog LMS module |
| [`docs/`](docs/README.md) | Imported architecture, data model, compliance, localization, UX and workflow documents |
| [`docs/data-model/`](docs/data-model/canonical-model.md) | PostgreSQL + PostGIS schema and ordered migrations |
| [`locales/`](locales/) | Server-rendered notification templates (Bangla and English) |
| [`tools/`](tools/) | i18n coverage, hardcoded-string, link checks and schema compliance assertions |
| [`MASTER_PROMPT.md`](MASTER_PROMPT.md) | Original Sobkichu specification, kept for provenance and compliance reasoning |
| [`CURRENT_STATE.md`](CURRENT_STATE.md) | What is actually built and verified in this backend |

## Stack (inherited, unchanged)

Node.js 20 + NestJS 11, PostgreSQL 16 + PostGIS, Redis, integer poisha money,
session tokens signed with `node:crypto`, a global deny-by-default auth guard.

## How it is built and tested

Only through GitHub Actions, matching Songjog's build authority:

- [`backend-api-ci.yml`](../.github/workflows/backend-api-ci.yml): lint, typecheck, unit, integration (real PostGIS + Redis) and compliance tests
- [`backend-schema-ci.yml`](../.github/workflows/backend-schema-ci.yml): schema, migrations, seed idempotency and compliance assertions
- [`backend-i18n-check.yml`](../.github/workflows/backend-i18n-check.yml): Bangla key coverage and hardcoded-string scan
- [`backend-docs-ci.yml`](../.github/workflows/backend-docs-ci.yml): internal Markdown links

A Codespaces environment is defined in [`.devcontainer/backend/`](../.devcontainer/backend/devcontainer.json).

## Not deployed

No hosting, SMS, push, payment aggregator, NID verification or object storage
provider is configured. Gateways log loudly when unconfigured. Any production
deployment needs the owner's decision on providers, hosting, data residency and
cost, plus the release gates in [`docs/RELEASE_GATES.md`](../docs/RELEASE_GATES.md).
