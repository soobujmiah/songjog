# Test server

The owner's choice (Dec 23, 2026): test on free services, move to paid
hosting once the product succeeds. Google Cloud's free machine needs billing
turned on, which needs a card charge, so for now the server runs on Render's
free plan (`render.yaml` at the repository root) with the database on Neon's
free plan. Neither needs a card. Render's free server sleeps after 15 idle
minutes and takes about a minute to wake.

The same Docker image also runs on any machine with the steps below.

The API applies the schema and migrations itself when it starts
(`migrate.cjs`, recorded in `schema_migration`).

What runs: PostGIS database, Redis cache, the API, and Caddy, which gets an
HTTPS certificate from Let's Encrypt for `<ip>.sslip.io` automatically, so no
domain purchase is needed for testing.

## Own machine (for example Google Cloud), first time

1. On the Google Cloud machine (Debian 12, ports 80 and 443 open):
   `git clone -b feature/unified-platform https://github.com/soobujmiah/songjog.git`
2. `bash songjog/backend/deploy/setup-server.sh`
3. It prints the server address. The app is built with
   `--dart-define=SONGJOG_API_BASE_URL=<that address>`.

## Update

`cd songjog && git pull && bash backend/deploy/setup-server.sh`

## Notes

- Secrets are generated on the server in `backend/deploy/.env` and never
  committed. Losing the machine loses them; sessions then need a new sign-in.
- The database is not backed up automatically yet. Do not keep real customer
  data on this test server.
- Payments stay off until sandbox keys are added.
