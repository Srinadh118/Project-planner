import { describe, expect, it, beforeEach, afterEach } from "vitest";
import { PGlite } from "@electric-sql/pglite";
import type { Database, TransactionClient, QueryResult } from "../src/db.js";
import { createApp } from "../src/app.js";
import type { AuthUser } from "../src/auth.js";
import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import http from "node:http";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const schema = await fs.readFile(path.join(root, "migrations/001_init.sql"), "utf8");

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

async function request(app: ReturnType<typeof createApp>, method: string, url: string, body?: unknown, token: string | null = "user-a") {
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
    "user-a": { id: "user-a", email: "a@example.com", name: "A" },
    "user-b": { id: "user-b", email: "b@example.com", name: "B" },
  };

  beforeEach(async () => {
    db = new PGlite();
    await db.exec(schema);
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

  it("isolates reads between users", async () => {
    const created = await request(app, "POST", "/api/sync", {
      changes: { projects: [{ id: "p1", name: "Mine", updated_at: "2025-01-01T00:00:00.000Z" }] },
    });
    expect(created.status).toBe(200);

    const other = await request(app, "GET", "/api/sync?since=2024-01-01T00:00:00.000Z", undefined, "user-b");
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
    }, "user-b");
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
