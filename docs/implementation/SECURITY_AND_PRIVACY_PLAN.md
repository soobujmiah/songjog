# Security and privacy plan — initial baseline

## Immediate release blocker

Historically `MainActivity` processed exported `test_action` intents without a release check; profile seeding deleted profiles and sale seeding wrote transactions. Phase 1 source changes now move test controls into a debug-only activity/source set and remove intent dispatch entirely. CI `48858898284` on `63e9125` passed source tests and checked the merged release manifest and unshrunk APK DEX for the known debug activity boundary. The CI APK is debug-signed and not distributable. This is not runtime proof: keep the issue critical until release-variant explicit-intent and method-channel tests show the path is closed on device and the production artifact is qualified. Do not ship as a production release without those gates.

## Trust model

Clients and network are untrusted; backend authentication, tenant and permission checks are authoritative. Threats include account takeover, invitation abuse, object enumeration, cross-tenant ID substitution, private cost leakage, malicious uploads, notification leakage, replayed payments and synchronization retries. Require secure transport, rate limits, input validation, deny-by-default authorization, access audit, session revocation and secure private file delivery. Do not put privileged secrets, payment provider keys or signing keys in the app or repository. Backend choices and key management need review.

Classify identity/contact, financial, academic, child/guardian and patient data by sensitivity. Minimize collection and notification payloads, limit retention and access, and log privileged actions without storing sensitive content. Existing diagnostic redaction is key-based and does not guarantee safe free-text messages or exceptions. Existing owner-data export includes cost and omits some tables; treat as sensitive and incomplete. Design explicit consent, support access, export, deletion and legal holds; balance deletion against mandatory immutable accounting history and jurisdiction-dependent retention. Obtain owner/legal decisions for minors, healthcare and retention rather than fabricating compliance.

## Verification and operations

Threat-model every boundary and test cross-tenant access, role escalation, revoked sessions, unauthorized enumeration, invitation replay, file download, payment webhook authenticity, upload safety, backup/restore and secret leakage in logs and exports. Run dependency and secret review, vulnerability triage and incident-response exercises. Record risk owner, severity and remediation. Encryption, trusted recovery, backup and security review remain unimplemented/unchecked; this document is not a security certification.

## Initial threat/control register

| Threat | Exposure | Target controls | Required evidence |
|---|---|---|---|
| Exported test intent | Previously native `onCreate` processed external action before debug checks; source mitigation is unverified on an actual release artifact | Debug-only native source set and removal of external intent dispatch; verify release native channel isolation | Release-variant explicit-intent and method-channel tests on current artifact; no device test executed yet. |
| Tenant ID substitution | Future client supplies IDs for records, files, reports and jobs | Server derives memberships, scope and tenant-bound references; deny by default | Negative integration matrix for each role/path, not UI hiding. |
| Diagnostic leak | Exceptions and free text can carry secrets or personal information despite key filtering | Avoid collecting sensitive free text; sanitize before persistence/export, safe support workflow, bounded retention | Tests injecting canary secrets in keys, values, exceptions and nested data; inspect local logs and exports. |
| Lost local data | SQLite failure leads to in-memory fallback that may look successful | Explicit durable-state/recovery design, preserve original DB, avoid fake save acknowledgement | Failure-injection and restart tests with preserved data. |
| Fake payment or webhook replay | Untrusted app or duplicate provider request may change financial state | Verified signatures and provider identifiers, idempotent state transitions, reconciliation | Provider contract tests with invalid/replayed callbacks and concurrent requests. |
| Unauthorized child record access | Broad staff/guardian roles may expose unrelated records | Assigned resource scopes, verified relationship and consent, audit and revocation | Teacher/guardian negative tests across students, schools and stale sessions. |

Retention, breach notification, consent age, legal holds and regulated medical data controls require jurisdiction-specific review; this register is a starting point, not a complete threat model or compliance certification.

## Data lifecycle and operational controls

1. **Collect:** acquire only fields needed for the stated workflow, record consent/guardian authority where applicable, and avoid creating global identity links without verification. Treat contact, child, financial and patient records as sensitive.
2. **Store:** use tenant-scoped database/object authorization, platform-backed credential storage and encryption in transit; at-rest encryption/key rotation and backups need the chosen infrastructure. Do not store bearer tokens or full sensitive exceptions in ordinary diagnostics.
3. **Use/share:** evaluate subject, active membership, organization, assignment and purpose at read/write/export time. Public listings and receipts use explicit field allowlists; audit finance, privileged access, consent and export events without logging private payloads.
4. **Retention/delete:** publish retention schedules and legal holds after jurisdiction/owner review. Revoke links and sessions immediately at server; separate account deletion from immutable legally required accounting retention and minimize remaining personal identifiers. Offline caches have bounded policy; a disconnected device cannot receive revocation instantly.
5. **Recover/respond:** use verified recovery, scoped backup restoration, tamper-evident audit, least-privilege support access and incident response procedures. Perform periodic restore and unauthorized-access drills before production.

Threat review must cover identity, authorization, tenant isolation, exposed Android components, private files, synchronization, payment callbacks, compromised device and operational credentials. Record severity, owner, mitigation and verified closure. No claim of complete regulatory compliance, penetration testing or secret scanning follows from this plan.
