#!/usr/bin/env bash
# Applies the schema and every migration once, recording each in
# schema_migration. Safe to run again: applied files are skipped.
set -euo pipefail
cd "$(dirname "$0")"
DATA_MODEL=../docs/data-model

psql_db() {
  docker compose exec -T db psql -U songjog -d songjog -v ON_ERROR_STOP=1 -q "$@"
}

psql_db -c "CREATE TABLE IF NOT EXISTS schema_migration (
  name text PRIMARY KEY,
  applied_at timestamptz NOT NULL DEFAULT now())"

apply() {
  local file=$1 name
  name=$(basename "$file")
  if [ "$(psql_db -tAc "SELECT 1 FROM schema_migration WHERE name = '$name'")" = "1" ]; then
    echo "skip  $name"
    return
  fi
  echo "apply $name"
  { echo "BEGIN;"; cat "$file"; echo "INSERT INTO schema_migration(name) VALUES ('$name');"; echo "COMMIT;"; } | psql_db
}

apply "$DATA_MODEL/phase-1-schema.sql"
for m in "$DATA_MODEL"/migrations/*.sql; do
  apply "$m"
done
echo "database is up to date"
