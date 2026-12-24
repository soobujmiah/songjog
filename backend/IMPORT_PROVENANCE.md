# Import provenance — Sobkichu → Songjog `backend/`

| Field | Value |
|---|---|
| Source repository | `soobujmiah/sobkichu` (public, same owner) |
| Source branch / commit | `main` @ `ae6da7ca3ea193c42f4d98df3481b58d127dee65` (2026-09-29) |
| Imported on | 2026-12-22, branch `feature/unified-platform` |
| Licence | Neither repository carries a licence file; both are owned by the same account and the API `package.json` declares `UNLICENSED`. No third-party source was imported. |
| History | Not rewritten or replayed. The Sobkichu repository keeps its complete history and remains the historical record; archiving it is a separate step that needs the owner's explicit approval. |
| Decision | [ADR 0004](../docs/adr/0004-unified-platform-sobkichu-consolidation.md) |

## Imported, unchanged in content

| Sobkichu path | Songjog path |
|---|---|
| `api/` (NestJS source, tests, config) | `backend/api/` |
| `docs/` (architecture, ADRs 0001–0005, compliance, data model + migrations, localization, UX, engineering, workflow, glossary, roadmap, original PDF) | `backend/docs/` |
| `locales/` | `backend/locales/` |
| `MASTER_PROMPT.md`, `CONTRIBUTING.md`, `CURRENT_STATE.md`, `.env.example` | `backend/` |
| `tools/{i18n_check,hardcoded_string_check,link_check,fix_imports,prettier_heuristics}.py`, `tools/schema_assertions.sql` | `backend/tools/` |
| `.devcontainer/*` | `.devcontainer/backend/` |
| `.github/pull_request_template.md` | `backend/docs/workflow/sobkichu-pull-request-template.md` |
| `.github/workflows/{api-ci,schema-ci,i18n-check,docs-ci}.yml` | `.github/workflows/backend-{api-ci,schema-ci,i18n-check,docs-ci}.yml` |

## Changed during import (path and identity only)

- Workflow paths prefixed with `backend/`; seed path `.devcontainer/backend/seed.sql`; push triggers also cover `feature/*` like Songjog's Flutter CI.
- CI and devcontainer database name/user/password renamed from `sobkichu` to `songjog` (local test values only, never production secrets).
- `api/package.json` name `@sobkichu/api` → `@songjog/api`, description updated.
- `tools/link_check.py`: escape boundary is now the enclosing repository root so `backend/docs` may link to `.github/` and `.devcontainer/`.
- Links in `docs/README.md`, `docs/workflow/github-workflow.md` and `docs/workflow/testing-strategy.md` re-pointed to the renamed workflow and devcontainer paths.
- Devcontainer mounts the Songjog repository and runs from `backend/`; Flutter dependencies resolve from `apps/android`.

## Not imported (duplicates of Songjog's own governance)

`.repo/`, `tools/repo_knowledge/`, `tools/doc_bridge.py`, `schemas/project-*.schema.json`, `PROJECT_CLASSIFICATION.yaml`, `SKB_KNOWLEDGE_SYNC.md`, `SKB_KNOWLEDGE_RETURN.md`, the `repo-contract` and `repo-knowledge-sync` workflows (Songjog already runs identical copies), and `mobile-ci.yml` (Songjog's Flutter app and `flutter-ci.yml` replace the never-scaffolded Sobkichu `mobile/`). The root `README.md` was replaced by [`README.md`](README.md).
