import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { pool } from "./db.js";

const here = path.dirname(fileURLToPath(import.meta.url));
const migrations = ["001_init.sql", "002_versions_created_at.sql"];
for (const migration of migrations) {
  const sql = await fs.readFile(path.resolve(here, `../migrations/${migration}`), "utf8");
  await pool.query(sql);
  console.log(`Applied migrations/${migration}`);
}
await pool.end();
