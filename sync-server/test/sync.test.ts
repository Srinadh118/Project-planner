import { describe, expect, it, beforeEach, afterEach } from "vitest";
import { createHash } from "node:crypto";
import { PGlite } from "@electric-sql/pglite";
import type { Database, TransactionClient, QueryResult } from "../src/db.js";
import { createApp } from "../src/app.js";
import type { AuthUser } from "../src/auth.js";
import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import http from "node:http";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const migrations = await Promise.all(["001_init.sql", "002_versions_created_at.sql", "003_status_tokens.sql"].map((file) => fs.readFile(path.join(root, "migrations", file), "utf8")));

function pgliteDatabase(db: PGlite): Database {
  const query = async <T = Record<string, unknown>>(text: string, values?: unknown[]): Promise<QueryResult<T>> => {
    const result = await db.query<T>(text, values);
    return { rows: result.rows };
  };
  return {
    query,
    async connect(): Promise<TransactionClient> {
      return { query, release() {} };
    },
  };
}

async function request(app: ReturnType<typeof createApp>, method: string, url: string, body?: unknown, token: string | null = "a.b.c") {
  const server = http.createServer(app);
  await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
  const address = server.address();
  if (!address || typeof address === "string") throw new Error("server did not start");
  try {
    const response = await fetch(`http://127.0.0.1:${address.port}${url}`, {
      method,
      headers: {
        ...(token === null ? {} : { Authorization: `Bearer ${token}` }),
        "Content-Type": "application/json",
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: response.status, body: await response.json() as Record<string, unknown> };
  } finally {
    await new Promise<void>((resolve, reject) => server.close((error) => error ? reject(error) : resolve()));
  }
}

describe("sync API", () => {
  let db: PGlite;
  let app: ReturnType<typeof createApp>;
  const users: Record<string, AuthUser> = {
    "a.b.c": { id: "google-a", email: "a@example.com", name: "A" },
    "b.b.c": { id: "google-b", email: "b@example.com", name: "B" },
  };

  beforeEach(async () => {
    db = new PGlite();
    for (const migration of migrations) await db.exec(migration);
    await db.query("INSERT INTO users (id, google_sub, email) VALUES ($1, $2, $3)", ["00000000-0000-4000-8000-000000000001", "seed-mcp", "mcp@example.com"]);
    await db.query("INSERT INTO api_tokens (user_id, name, token_hash) VALUES ($1, $2, $3)", ["00000000-0000-4000-8000-000000000001", "test", createHash("sha256").update("mcp-valid").digest("hex")]);
    await db.query("INSERT INTO api_tokens (user_id, name, token_hash, revoked_at) VALUES ($1, $2, $3, now())", ["00000000-0000-4000-8000-000000000001", "revoked", createHash("sha256").update("mcp-revoked").digest("hex")]);
    app = createApp({
      db: pgliteDatabase(db),
      verifyToken: async (token) => users[token] ?? (() => { throw new Error("bad token"); })(),
    });
  });

  afterEach(async () => {
    await db.close();
  });

  it("allows unauthenticated health checks but protects sync", async () => {
    const health = await request(app, "GET", "/api/health", undefined, null);
    expect(health.status).toBe(200);
    expect(health.body).toEqual({ ok: true });

    const sync = await request(app, "GET", "/api/sync?since=2024-01-01T00:00:00.000Z", undefined, null);
    expect(sync.status).toBe(401);
  });

  it("authenticates valid MCP tokens and rejects revoked or unknown tokens", async () => {
    expect((await request(app, "GET", "/api/sync?since=2024-01-01T00:00:00.000Z", undefined, "mcp-valid")).status).toBe(200);
    expect((await request(app, "GET", "/api/sync?since=2024-01-01T00:00:00.000Z", undefined, "mcp-revoked")).status).toBe(401);
    expect((await request(app, "GET", "/api/sync?since=2024-01-01T00:00:00.000Z", undefined, "mcp-unknown")).status).toBe(401);
  });

  it("assigns authenticated source and round-trips version status with a planning default", async () => {
    const appWrite = await request(app, "POST", "/api/sync", { changes: { projects: [{ id: "p-source", name: "App", updated_at: "2025-01-01T00:00:00.000Z", source: "mcp" }], versions: [{ id: "v-source", project_id: "p-source", name: "v1", status: "active", created_at: "2025-01-01T00:00:00.000Z", updated_at: "2025-01-01T00:00:00.000Z", source: "mcp" }] } });
    expect(appWrite.status).toBe(200);
    expect((appWrite.body.versions as Array<Record<string, unknown>>)[0]).toMatchObject({ status: "active", source: "app" });
    const mcpWrite = await request(app, "POST", "/api/sync", { changes: { projects: [{ id: "p-mcp", name: "MCP", updated_at: "2025-01-02T00:00:00.000Z" }], versions: [{ id: "v-default", project_id: "p-mcp", name: "v1", created_at: "2025-01-02T00:00:00.000Z", updated_at: "2025-01-02T00:00:00.000Z" }] } }, "mcp-valid");
    expect(mcpWrite.status).toBe(200);
    expect((mcpWrite.body.versions as Array<Record<string, unknown>>)[0]).toMatchObject({ status: "planning", source: "mcp" });
    const token = await db.query<{ last_used_at: string | null }>("SELECT last_used_at FROM api_tokens WHERE token_hash = $1", [createHash("sha256").update("mcp-valid").digest("hex")]);
    expect(token.rows[0].last_used_at).not.toBeNull();
  });

  it("isolates reads between users", async () => {
    const created = await request(app, "POST", "/api/sync", {
      changes: { projects: [{ id: "p1", name: "Mine", updated_at: "2025-01-01T00:00:00.000Z" }] },
    });
    expect(created.status).toBe(200);

    const other = await request(app, "GET", "/api/sync?since=2024-01-01T00:00:00.000Z", undefined, "b.b.c");
    expect(other.status).toBe(200);
    expect(other.body.projects).toEqual([]);
  });

  it("applies dependencies in project order even when tasks arrive first", async () => {
    const result = await request(app, "POST", "/api/sync", {
      changes: {
        tasks: [{ id: "t1", project_id: "p1", title: "task", updated_at: "2025-01-01T00:00:00.000Z" }],
        projects: [{ id: "p1", name: "Ordered", updated_at: "2025-01-01T00:00:00.000Z" }],
      },
    });
    expect(result.status).toBe(200);
    expect((result.body.tasks as Array<Record<string, unknown>>)[0].id).toBe("t1");
  });

  it("returns structured 403 details for a missing project parent", async () => {
    const result = await request(app, "POST", "/api/sync", {
      changes: { tasks: [{ id: "t-missing", project_id: "missing", title: "task", updated_at: "2025-01-01T00:00:00.000Z" }] },
    });
    expect(result.status).toBe(403);
    expect(result.body).toMatchObject({ table: "tasks", id: "t-missing" });
    expect(result.body.error).toContain("parent not in payload");
  });

  it("rejects writes referencing another user's project", async () => {
    await request(app, "POST", "/api/sync", {
      changes: { projects: [{ id: "p1", name: "A's project", updated_at: "2025-01-01T00:00:00.000Z" }] },
    });

    const forged = await request(app, "POST", "/api/sync", {
      changes: { tasks: [{ id: "t1", project_id: "p1", title: "forged", updated_at: "2025-01-02T00:00:00.000Z" }] },
    }, "b.b.c");
    expect(forged.status).toBe(403);
    expect(forged.body).toMatchObject({ table: "tasks", id: "t1" });
  });

  it("keeps the newest updated_at when an older change arrives", async () => {
    const newest = { id: "p1", name: "new", updated_at: "2025-01-02T00:00:00.000Z" };
    await request(app, "POST", "/api/sync", { changes: { projects: [newest] } });

    const stale = await request(app, "POST", "/api/sync", {
      changes: { projects: [{ ...newest, name: "stale", updated_at: "2025-01-01T00:00:00.000Z" }] },
    });
    expect(stale.status).toBe(200);
    expect((stale.body.projects as Array<Record<string, unknown>>)[0].name).toBe("new");
  });

  it("propagates soft deletes", async () => {
    const project = { id: "p1", name: "to delete", updated_at: "2025-01-01T00:00:00.000Z" };
    await request(app, "POST", "/api/sync", { changes: { projects: [project] } });

    const deleted = await request(app, "POST", "/api/sync", {
      changes: { projects: [{ ...project, deleted_at: "2025-01-03T00:00:00.000Z", updated_at: "2025-01-03T00:00:00.000Z" }] },
    });
    expect(deleted.status).toBe(200);
    expect((deleted.body.projects as Array<Record<string, unknown>>)[0].deleted_at).not.toBeNull();
  });

  it("returns only rows newer than the since cursor", async () => {
    await request(app, "POST", "/api/sync", {
      changes: { projects: [{ id: "old", name: "old", updated_at: "2025-01-01T00:00:00.000Z" }] },
    });
    await request(app, "POST", "/api/sync", {
      changes: { projects: [{ id: "new", name: "new", updated_at: "2025-01-03T00:00:00.000Z" }] },
    });

    const since = await request(app, "GET", "/api/sync?since=2025-01-02T00:00:00.000Z");
    expect((since.body.projects as Array<Record<string, unknown>>).map((row) => row.id)).toEqual(["new"]);
  });
});
