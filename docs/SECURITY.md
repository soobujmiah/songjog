# Security and privacy

## Today (on the phone)

- **Data stays on the phone.** Each organization's data is in its own SQLite database in the app's private storage. Nothing is sent to a server.
- **App lock** uses the phone's own screen lock (fingerprint, face, PIN).
- **Staff access:** the owner gives staff a PIN of 4 to 6 digits and chooses what each one may do. PINs are stored as salted SHA-256 hashes; after 5 wrong tries the app waits 30 seconds. Staff cannot edit money entries. Treat the PIN as a counter lock, not account security, until staff sign in through the server.
- **Money integrity:** finished money entries are never edited or deleted, and every change to any record is logged with who changed it and what changed.
- **Sharing:** receipts, certificates and member passes carry only what the document needs: no internal tokens, staff details or diagnostics. A member pass holds one person's own records only.
- **Backups and exports** are files the owner saves or shares from settings. Diagnostic exports filter known sensitive keys; free text in errors can still hold values, so they are shared only when the owner chooses.
- **Personal wallet** keeps records only; it does not hold, send or receive money.

## Secrets

- No secrets are committed. The release signing key lives in four GitHub secrets (`SONGJOG_KEYSTORE_BASE64`, `SONGJOG_KEYSTORE_PASSWORD`, `SONGJOG_KEY_ALIAS`, `SONGJOG_KEY_PASSWORD`) used only by the release workflow.
- Payment gateways run in sandbox only. Live merchant keys need the owner's explicit approval.

## Before connecting the server

- server-side authorization on every organization-scoped call, with tests that one organization cannot read another's data
- session tokens in Android Keystore-backed storage, not preferences
- authenticated, organization-scoped backup and restore; idempotent sync
- review of logs for sensitive data; dependency and secret scanning
- provider approval and security review before any live payment collection

See also [ADR 0001](adr/0001-trusted-multitenant-boundary.md) and [ADR 0002](adr/0002-financial-integrity-boundary.md).
