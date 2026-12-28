CREATE TABLE IF NOT EXISTS users (
  id text PRIMARY KEY,
  email text UNIQUE NOT NULL,
  name text,
  is_admin boolean NOT NULL DEFAULT false,
  last_seen_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS projects (
  id text PRIMARY KEY,
  user_id text NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  name text,
  "desc" text,
  status text,
  created_at timestamptz,
  updated_at timestamptz NOT NULL,
  deleted_at timestamptz
);

CREATE TABLE IF NOT EXISTS versions (
  id text PRIMARY KEY,
  user_id text NOT NULL,
  project_id text NOT NULL,
  name text,
  goal text,
  target text,
  status text,
  shipped_at timestamptz,
  updated_at timestamptz NOT NULL,
  deleted_at timestamptz
);

CREATE TABLE IF NOT EXISTS tasks (
  id text PRIMARY KEY,
  user_id text NOT NULL,
  project_id text NOT NULL,
  version_id text,
  title text,
  done boolean,
  done_at timestamptz,
  due text,
  priority text,
  created_at timestamptz,
  position integer,
  updated_at timestamptz NOT NULL,
  deleted_at timestamptz
);

CREATE TABLE IF NOT EXISTS history (
  id text PRIMARY KEY,
  user_id text NOT NULL,
  project_id text,
  at timestamptz,
  kind text,
  text text,
  deleted_at timestamptz,
  updated_at timestamptz NOT NULL
);


CREATE INDEX IF NOT EXISTS projects_user_updated_idx ON projects (user_id, updated_at);
CREATE INDEX IF NOT EXISTS versions_user_updated_idx ON versions (user_id, updated_at);
CREATE INDEX IF NOT EXISTS tasks_user_updated_idx ON tasks (user_id, updated_at);
CREATE INDEX IF NOT EXISTS history_user_updated_idx ON history (user_id, updated_at);
