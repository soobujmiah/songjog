#!/usr/bin/env bash
# One-time setup of the Songjog test server on a fresh Debian or Ubuntu
# machine (for example Google Cloud's free e2-micro). Run it again to update:
# it keeps the existing secrets and data.
#
#   bash backend/deploy/setup-server.sh
#
# Secrets are generated on the server into backend/deploy/.env (readable by
# this user only) and never leave it.
set -euo pipefail
cd "$(dirname "$0")"

# 1. Swap: a 1 GB machine needs room to build the API.
if ! swapon --show | grep -q /swapfile; then
  echo "== adding 2 GB swap"
  sudo fallocate -l 2G /swapfile
  sudo chmod 600 /swapfile
  sudo mkswap /swapfile >/dev/null
  sudo swapon /swapfile
  grep -q '^/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab >/dev/null
fi

# 2. Docker.
if ! command -v docker >/dev/null; then
  echo "== installing Docker"
  curl -fsSL https://get.docker.com | sudo sh
fi
DOCKER="docker"
if ! docker info >/dev/null 2>&1; then
  DOCKER="sudo docker"
fi

# 3. Secrets and settings, made once.
if [ ! -f .env ]; then
  echo "== generating secrets"
  ip=$(curl -fsS -H 'Metadata-Flavor: Google' \
    http://metadata.google.internal/computeMetadata/v1/instance/network-interfaces/0/access-configs/0/external-ip \
    || curl -fsS https://api.ipify.org)
  umask 077
  cat > .env <<ENV
DB_PASSWORD=$(openssl rand -hex 24)
SESSION_SECRET=$(openssl rand -hex 32)
OTP_SECRET=$(openssl rand -hex 32)
PAYMENT_WEBHOOK_SECRET=$(openssl rand -hex 32)
SITE_ADDRESS=${ip//./-}.sslip.io
GOOGLE_CLIENT_IDS=932054414287-gvhd0clsdemru1or3525883onkj4v22q.apps.googleusercontent.com
PLATFORM_ADMIN_USER_IDS=
ENV
fi
site=$(grep '^SITE_ADDRESS=' .env | cut -d= -f2)

# 4. Start everything and bring the database up to date.
echo "== building and starting (the first build takes several minutes)"
$DOCKER compose up -d --build
if [ "$DOCKER" = "sudo docker" ]; then
  sed 's/docker compose/sudo docker compose/' migrate.sh | bash -s
else
  ./migrate.sh
fi
$DOCKER compose restart api >/dev/null

# 5. Check from outside.
echo "== waiting for https://$site/health"
for _ in $(seq 1 60); do
  if curl -fsS "https://$site/health" >/dev/null 2>&1; then
    echo
    echo "Songjog server is running at: https://$site"
    exit 0
  fi
  sleep 5
done
echo "The server did not answer yet. Logs: $DOCKER compose logs --tail 50"
exit 1
