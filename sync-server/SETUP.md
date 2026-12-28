# Sync server setup

`sync-server` is an Express API deployed as one Vercel serverless function. It stores client-owned IDs and uses Google ID tokens for user identity.

## Environment variables

Create `.env` locally (or configure the same variables in Vercel):

- `DATABASE_URL` — Neon PostgreSQL connection string. Use the pooled connection string for serverless deployments.
- `GOOGLE_CLIENT_ID` — the Google OAuth web client ID used by the web/mobile clients.
- `ALLOWED_ORIGIN` — the one browser origin allowed by CORS, for example `https://planner.example.com`.
- `PORT` — local development port (defaults to `3000`).
- `NODE_ENV` — `development`, `test`, or `production`.

Do not commit `.env` or credentials. `.env.example` documents the variable names.

## Google OAuth client

In Google Cloud Console:

1. Configure the OAuth consent screen and add the required test users while the app is in testing.
2. Create a **Web application** OAuth client.
3. Add the deployed frontend URL as an **Authorized JavaScript origin** (for example, `https://planner.example.com`).
4. Add the frontend callback URL(s) as **Authorized redirect URIs**. Include the local callback URI used by development, such as `http://localhost:3000/auth/callback`, if applicable.
5. Set `GOOGLE_CLIENT_ID` to this client ID. The server verifies the Google ID token audience against it; no Google client secret is needed by this API.

## Neon and migrations

Create a Neon PostgreSQL project, copy its `DATABASE_URL`, and run the migration from this directory:

```sh
pnpm migrate
```

The migration creates `users`, `projects`, `versions`, `tasks`, and `history`. Client IDs are stored as-is; the server never generates IDs. Soft deletes remain in the database and are included in sync responses.

## Local development

```sh
pnpm install
pnpm migrate
pnpm dev
```

The API is available at `http://localhost:3000/api`. Every API route requires `Authorization: Bearer <google-id-token>`; CORS is restricted to `ALLOWED_ORIGIN`.

## Vercel deployment

Link this directory to the Vercel project, configure the environment variables for the Production environment, then deploy:

```sh
vercel --prod
```

`api/[...path].js` re-exports the Express app and `vercel.json` routes all paths to it on Node.js 20 or newer.
