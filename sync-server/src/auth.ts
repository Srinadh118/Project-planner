import { createHash } from "node:crypto";
import { OAuth2Client } from "google-auth-library";
import type { Request, Response, NextFunction } from "express";
import type { Database } from "./db.js";

declare global {
  namespace Express {
    interface Request { userId?: string; source?: "app" | "mcp" }
  }
}

export interface AuthUser {
  id: string;
  email: string;
  name: string | null;
}

export type VerifyToken = (token: string) => Promise<AuthUser>;

export function googleTokenVerifier(clientId: string | undefined): VerifyToken {
  const client = new OAuth2Client(clientId);
  return async (token) => {
    if (!clientId) throw new Error("GOOGLE_CLIENT_ID is not configured");
    const ticket = await client.verifyIdToken({ idToken: token, audience: clientId });
    const payload = ticket.getPayload();
    if (!payload?.sub || !payload.email) throw new Error("Google token has no user identity");
    return { id: payload.sub, email: payload.email, name: payload.name ?? null };
  };
}

export function authMiddleware(db: Database, verifyToken: VerifyToken) {
  return async (req: Request, res: Response, next: NextFunction): Promise<void> => {
    const match = req.header("authorization")?.match(/^Bearer\s+(.+)$/i);
    if (!match) {
      res.status(401).json({ error: "Missing bearer token" });
      return;
    }
    const token = match[1];
    if (token.split(".").length === 3) {
      try {
        const user = await verifyToken(token);
        const result = await db.query<{ id: string }>(
          `INSERT INTO users (google_sub, email, name, last_seen_at)
           VALUES ($1, $2, $3, now())
           ON CONFLICT (google_sub) DO UPDATE SET email = EXCLUDED.email, name = EXCLUDED.name, last_seen_at = now()
           RETURNING id`,
          [user.id, user.email, user.name],
        );
        req.userId = result.rows[0].id;
        req.source = "app";
        res.locals.user = user;
        next();
      } catch {
        res.status(401).json({ error: "Invalid bearer token" });
      }
      return;
    }
    try {
      const tokenHash = createHash("sha256").update(token).digest("hex");
      const result = await db.query<{ user_id: string }>(
        "UPDATE api_tokens SET last_used_at = now() WHERE token_hash = $1 AND revoked_at IS NULL RETURNING user_id",
        [tokenHash],
      );
      const userId = result.rows[0]?.user_id;
      if (!userId) {
        res.status(401).json({ error: "Invalid bearer token" });
        return;
      }
      req.userId = userId;
      req.source = "mcp";
      next();
    } catch {
      res.status(401).json({ error: "Invalid bearer token" });
    }
  };
}
