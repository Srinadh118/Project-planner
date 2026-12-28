import { OAuth2Client } from "google-auth-library";
import type { Request, Response, NextFunction } from "express";
import type { Database } from "./db.js";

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
    try {
      const header = req.header("authorization");
      const match = header?.match(/^Bearer\s+(.+)$/i);
      if (!match) {
        res.status(401).json({ error: "Missing bearer token" });
        return;
      }
      const user = await verifyToken(match[1]);
      await db.query(
        `INSERT INTO users (id, email, name, last_seen_at)
         VALUES ($1, $2, $3, now())
         ON CONFLICT (id) DO UPDATE SET email = EXCLUDED.email, name = EXCLUDED.name, last_seen_at = now()`,
        [user.id, user.email, user.name],
      );
      res.locals.user = user;
      next();
    } catch {
      res.status(401).json({ error: "Invalid bearer token" });
    }
  };
}
