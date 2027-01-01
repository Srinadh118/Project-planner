import express, { type Request, type Response, type NextFunction } from "express";
import cors from "cors";
import dotenv from "dotenv";
import { authMiddleware, googleTokenVerifier, type VerifyToken } from "./auth.js";
import { pool, type Database, type Queryable, type TransactionClient } from "./db.js";

dotenv.config();

const syncTables = ["projects", "versions", "tasks", "history"] as const;
type SyncTable = (typeof syncTables)[number];
type Row = Record<string, unknown>;
type SyncChanges = Record<SyncTable, Row[]>;

const fields: Record<SyncTable, string[]> = {
  projects: ["name", "desc", "status", "created_at", "updated_at", "deleted_at", "source"],
  versions: ["project_id", "name", "goal", "target", "status", "shipped_at", "created_at", "updated_at", "deleted_at", "source"],
  tasks: ["project_id", "version_id", "title", "done", "done_at", "due", "priority", "created_at", "position", "updated_at", "deleted_at", "source"],
  history: ["project_id", "at", "kind", "text", "deleted_at", "updated_at", "source"],
};

function emptyChanges(): SyncChanges {
  return { projects: [], versions: [], tasks: [], history: [] };
}

function userFrom(req: Request): string {
  if (!req.userId) throw new Error("Authenticated user missing");
  return req.userId;
}

function isRow(value: unknown): value is Row {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function parseChanges(value: unknown): SyncChanges {
  if (!isRow(value)) throw new Error("changes must be an object");
  const result = emptyChanges();
  for (const table of syncTables) {
    const rows = value[table];
    if (rows === undefined) continue;
    if (!Array.isArray(rows) || !rows.every(isRow)) throw new Error(`${table} must be an array of objects`);
    result[table] = rows;
  }
  return result;
}

function validateRow(row: Row, table: SyncTable): string {
  if (typeof row.id !== "string" || row.id.length === 0) throw new Error(`${table} row requires a non-empty id`);
  if (typeof row.updated_at !== "string" && !(row.updated_at instanceof Date)) {
    throw new Error(`${table}/${row.id} requires updated_at`);
  }
  if (table !== "projects" && typeof row.project_id !== "string") {
    throw new Error(`${table}/${row.id} requires project_id`);
  }
  return row.id;
}

class SyncForbiddenError extends Error {
  constructor(message: string, readonly table: SyncTable, readonly id: string) {
    super(message);
    this.name = "Forbidden";
  }
}

async function assertProjectOwnership(db: Queryable, userId: string, table: SyncTable, id: string, projectId: string): Promise<void> {
  const result = await db.query<{ id: string; user_id: string }>(
    "SELECT id, user_id FROM projects WHERE id = $1",
    [projectId],
  );
  const project = result.rows[0];
  if (!project) throw new SyncForbiddenError(`${table}/${id}: parent not in payload`, table, id);
  if (project.user_id !== userId) throw new SyncForbiddenError(`${table}/${id} belongs to another user's project`, table, id);
}

async function assertProjectRowOwnership(db: Queryable, userId: string, id: string): Promise<void> {
  const result = await db.query<{ user_id: string }>("SELECT user_id FROM projects WHERE id = $1", [id]);
  const project = result.rows[0];
  if (project && project.user_id !== userId) throw new SyncForbiddenError("projects row belongs to another user", "projects", id);
}

async function upsertRows(db: TransactionClient, userId: string, source: "app" | "mcp", table: SyncTable, rows: Row[]): Promise<void> {
  for (const row of rows) {
    const id = validateRow(row, table);
    const rowFields = fields[table];
    const columns = ["id", "user_id", ...rowFields];
    const values: unknown[] = [id, userId, ...rowFields.map((field) => field === "source" ? source : field === "status" && table === "versions" ? row[field] ?? "planning" : row[field] ?? null)];
    const placeholders = values.map((_, index) => `$${index + 1}`).join(", ");
    const assignments = rowFields
      .filter((field) => !(table === "versions" && field === "created_at"))
      .map((field) => `"${field}" = EXCLUDED."${field}"`)
      .join(", ");
    await db.query(
      `INSERT INTO ${table} (${columns.map((column) => `"${column}"`).join(", ")})
       VALUES (${placeholders})
       ON CONFLICT (id) DO UPDATE SET ${assignments}
       WHERE ${table}.user_id = $2 AND EXCLUDED.updated_at >= ${table}.updated_at`,
      values,
    );
  }
}

async function selectIds(db: Queryable, userId: string, table: SyncTable, ids: string[]): Promise<Row[]> {
  if (ids.length === 0) return [];
  const result = await db.query<Row>(
    `SELECT * FROM ${table} WHERE user_id = $1 AND id = ANY($2::text[]) ORDER BY updated_at, id`,
    [userId, ids],
  );
  return result.rows;
}

async function selectSince(db: Queryable, userId: string, table: SyncTable, since: string): Promise<Row[]> {
  const result = await db.query<Row>(
    `SELECT * FROM ${table} WHERE user_id = $1 AND updated_at > $2::timestamptz ORDER BY updated_at, id`,
    [userId, since],
  );
  return result.rows;
}

export interface AppOptions {
  db?: Database;
  verifyToken?: VerifyToken;
}

export function createApp(options: AppOptions = {}) {
  const db: Database = options.db ?? (pool as unknown as Database);
  const verifyToken = options.verifyToken ?? googleTokenVerifier(process.env.GOOGLE_CLIENT_ID);
  const app = express();

  app.use(cors({ origin: process.env.ALLOWED_ORIGIN, credentials: false }));
  app.use(express.json({ limit: "2mb" }));
  app.get("/api/health", (_req, res) => res.json({ ok: true }));
  app.use(authMiddleware(db, verifyToken));

  app.get("/api/sync", async (req, res, next) => {
    try {
      const since = req.query.since;
      if (typeof since !== "string" || Number.isNaN(Date.parse(since))) {
        res.status(400).json({ error: "since must be a valid ISO timestamp" });
        return;
      }
      const userId = userFrom(req);
      const [projects, versions, tasks, history] = await Promise.all(
        syncTables.map((table) => selectSince(db, userId, table, since)),
      );
      const serverTime = (await db.query<{ server_time: string }>("SELECT now() AS server_time")).rows[0].server_time;
      res.json({ serverTime, projects, versions, tasks, history });
    } catch (error) {
      next(error);
    }
  });

  app.post("/api/sync", async (req, res, next) => {
    let client: TransactionClient | undefined;
    try {
      const changes = parseChanges(req.body?.changes);
      const userId = userFrom(req);
      const source = req.source ?? "app";
      for (const table of syncTables) for (const row of changes[table]) validateRow(row, table);

      const transaction = await db.connect();
      client = transaction;
      await transaction.query("BEGIN");
      const serverTime = (await transaction.query<{ server_time: string }>("SELECT now() AS server_time")).rows[0].server_time;

      // Projects must land first. This also makes a project included in the same
      // request available to the dependency checks below.
      await upsertRows(transaction, userId, source, "projects", changes.projects);
      for (const row of changes.projects) await assertProjectRowOwnership(transaction, userId, row.id as string);
      for (const table of ["versions", "tasks", "history"] as const) {
        for (const row of changes[table]) {
          await assertProjectOwnership(transaction, userId, table, row.id as string, row.project_id as string);
        }
        await upsertRows(transaction, userId, source, table, changes[table]);
      }
      await transaction.query("COMMIT");

      const response = emptyChanges();
      for (const table of syncTables) {
        response[table] = await selectIds(db, userId, table, changes[table].map((row) => row.id as string));
      }
      res.json({ serverTime, ...response });
    } catch (error) {
      if (client) {
        try { await client.query("ROLLBACK"); } catch { /* preserve original error */ }
      }
      next(error);
    } finally {
      client?.release();
    }
  });

  app.use((error: unknown, _req: Request, res: Response, _next: NextFunction) => {
    const message = error instanceof Error ? error.message : "Internal server error";
    const status = error instanceof Error && error.name === "Forbidden"
      ? 403
      : message.includes("requires") || message.includes("must be") ? 400 : 500;
    if (error instanceof SyncForbiddenError) {
      res.status(403).json({ error: message, table: error.table, id: error.id });
      return;
    }
    res.status(status).json({ error: message });
  });
  return app;
}

export default createApp();
