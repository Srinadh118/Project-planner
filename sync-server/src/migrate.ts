import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { pool } from "./db.js";

const here = path.dirname(fileURLToPath(import.meta.url));
const migrations = ["001_init.sql", "002_versions_created_at.sql", "003_status_tokens.sql"];
await pool.query("CREATE TABLE IF NOT EXISTS schema_migrations (name text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now())");
const existingSchema = await pool.query<{ created_at: string | null; source: string | null; google_sub: string | null }>(
  `SELECT
     (SELECT column_name FROM information_schema.columns WHERE table_name = 'versions' AND column_name = 'created_at' LIMIT 1) AS created_at,
     (SELECT column_name FROM information_schema.columns WHERE table_name = 'versions' AND column_name = 'source' LIMIT 1) AS source,
     (SELECT column_name FROM information_schema.columns WHERE table_name = 'users' AND column_name = 'google_sub' LIMIT 1) AS google_sub`,
);
if (existingSchema.rows[0]?.created_at) {
  await pool.query("INSERT INTO schema_migrations (name) VALUES ('001_init.sql'), ('002_versions_created_at.sql') ON CONFLICT DO NOTHING");
}
if (existingSchema.rows[0]?.source && existingSchema.rows[0]?.google_sub) {
  await pool.query("INSERT INTO schema_migrations (name) VALUES ('003_status_tokens.sql') ON CONFLICT DO NOTHING");
}
for (const migration of migrations) {
  const applied = await pool.query("SELECT 1 FROM schema_migrations WHERE name = $1", [migration]);
  if (applied.rowCount) continue;
  const sql = await fs.readFile(path.resolve(here, `../migrations/${migration}`), "utf8");
  await pool.query("BEGIN");
  try {
    await pool.query(sql);
    await pool.query("INSERT INTO schema_migrations (name) VALUES ($1)", [migration]);
    await pool.query("COMMIT");
    console.log(`Applied migrations/${migration}`);
  } catch (error) {
    await pool.query("ROLLBACK");
    throw error;
  }
}
await pool.query("ALTER TABLE users ALTER COLUMN id SET DEFAULT gen_random_uuid()");
await pool.end();
