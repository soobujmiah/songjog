// Applies the schema and every migration once, at container start, recording
// each in schema_migration (the same table migrate.sh uses). Safe to run on
// every start: applied files are skipped. Each file runs in one transaction.
'use strict';

const fs = require('fs');
const path = require('path');
const { Client } = require('pg');

const SQL_DIR = process.env.SQL_DIR || '/app/sql';

async function main() {
  const url = process.env.DATABASE_URL;
  if (!url) throw new Error('DATABASE_URL is not configured');
  const client = new Client({ connectionString: url });
  await client.connect();
  try {
    await client.query(`CREATE TABLE IF NOT EXISTS schema_migration (
      name text PRIMARY KEY,
      applied_at timestamptz NOT NULL DEFAULT now())`);
    const migrations = fs
      .readdirSync(path.join(SQL_DIR, 'migrations'))
      .filter((name) => name.endsWith('.sql'))
      .sort()
      .map((name) => path.join(SQL_DIR, 'migrations', name));
    for (const file of [path.join(SQL_DIR, 'phase-1-schema.sql'), ...migrations]) {
      const name = path.basename(file);
      const done = await client.query('SELECT 1 FROM schema_migration WHERE name = $1', [name]);
      if (done.rowCount > 0) continue;
      console.log(`apply ${name}`);
      await client.query('BEGIN');
      try {
        await client.query(fs.readFileSync(file, 'utf8'));
        await client.query('INSERT INTO schema_migration(name) VALUES ($1)', [name]);
        await client.query('COMMIT');
      } catch (error) {
        await client.query('ROLLBACK');
        throw new Error(`${name}: ${error.message}`);
      }
    }
    console.log('database is up to date');
  } finally {
    await client.end();
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exit(1);
});
