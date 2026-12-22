# Test server

The owner's choice (Dec 23, 2026): run the test server on Google Cloud's free
e2-micro machine; move to paid hosting once the product succeeds.

What runs: PostGIS database, Redis cache, the API, and Caddy, which gets an
HTTPS certificate from Let's Encrypt for `<ip>.sslip.io` automatically, so no
domain purchase is needed for testing.

## First time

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
