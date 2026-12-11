# Production and release strategy — draft

Production is blocked: native exported test intents can mutate data; release build uses debug signing; authentication, tenant isolation, trusted entitlements and a validated backend are absent; financial and migration guarantees remain unproven. Existing `../RELEASE_GATES.md` contains historical component evidence and must not be interpreted as a current release approval.

## Gates

1. Close and independently verify the native test-intent attack path on the release variant, review merged manifest and debug channel; no debug signing or private key in source.
2. Meet documented functional, financial, migration, authorization, isolation, privacy, accessibility and localization criteria with current-commit automated results and applicable device evidence.
3. Validate production configuration, securely managed signing and secrets, reproducible CI artifact, SBOM/dependency review, rollback, backups and restore, monitoring, on-call/incident response and privacy/legal obligations. Set recovery objectives and owners.
4. Verify actual provider integrations and reconciliations, subscription rules and cancellation/data access. Do not claim payment or sync operates before real end-to-end verification.
5. Conduct staged deployment only with owner approval, an authorized environment and no unapproved financial commitment. Capture artifact hash, version, test/device/security evidence and explicit go/no-go; retain recovery plan.

Define target distribution, production ownership, hosting/cost, legal/tax, data residency and incident response with the owner before irreversible or paid operations. No release artifact has been built or deployed in this session.
