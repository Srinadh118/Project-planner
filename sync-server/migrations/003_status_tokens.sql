
ALTER TABLE users ADD COLUMN IF NOT EXISTS google_sub text;
ALTER TABLE users ADD COLUMN IF NOT EXISTS migration_id uuid DEFAULT gen_random_uuid();
UPDATE users SET google_sub = id WHERE google_sub IS NULL;
UPDATE users SET migration_id = gen_random_uuid() WHERE migration_id IS NULL;

ALTER TABLE projects DROP CONSTRAINT IF EXISTS projects_user_id_fkey;
UPDATE projects p SET user_id = u.migration_id::text FROM users u WHERE p.user_id = u.id;
UPDATE versions v SET user_id = u.migration_id::text FROM users u WHERE v.user_id = u.id;
UPDATE tasks t SET user_id = u.migration_id::text FROM users u WHERE t.user_id = u.id;
UPDATE history h SET user_id = u.migration_id::text FROM users u WHERE h.user_id = u.id;

ALTER TABLE projects ALTER COLUMN user_id TYPE uuid USING user_id::uuid;
ALTER TABLE versions ALTER COLUMN user_id TYPE uuid USING user_id::uuid;
ALTER TABLE tasks ALTER COLUMN user_id TYPE uuid USING user_id::uuid;
ALTER TABLE history ALTER COLUMN user_id TYPE uuid USING user_id::uuid;
ALTER TABLE users DROP CONSTRAINT users_pkey CASCADE;
ALTER TABLE users DROP COLUMN id;
ALTER TABLE users RENAME COLUMN migration_id TO id;
ALTER TABLE users ALTER COLUMN id SET NOT NULL;
ALTER TABLE users ALTER COLUMN id SET DEFAULT gen_random_uuid();
ALTER TABLE users ADD CONSTRAINT users_pkey PRIMARY KEY (id);
CREATE UNIQUE INDEX IF NOT EXISTS users_google_sub_idx ON users (google_sub);
ALTER TABLE projects ADD CONSTRAINT projects_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;

ALTER TABLE versions ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'planning';
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'versions' AND column_name = 'active') THEN
    UPDATE versions SET status = CASE WHEN active = true THEN 'active' ELSE 'inactive' END;
    ALTER TABLE versions DROP COLUMN active;
  ELSE
    UPDATE versions SET status = CASE status WHEN 'active' THEN 'active' WHEN 'planned' THEN 'planning' WHEN 'planning' THEN 'planning' ELSE 'inactive' END;
  END IF;
END $$;
ALTER TABLE versions DROP CONSTRAINT IF EXISTS versions_status_check;
ALTER TABLE versions ADD CONSTRAINT versions_status_check CHECK (status IN ('planning', 'active', 'inactive'));

ALTER TABLE projects ADD COLUMN IF NOT EXISTS source text NOT NULL DEFAULT 'app';
ALTER TABLE versions ADD COLUMN IF NOT EXISTS source text NOT NULL DEFAULT 'app';
ALTER TABLE tasks ADD COLUMN IF NOT EXISTS source text NOT NULL DEFAULT 'app';
ALTER TABLE history ADD COLUMN IF NOT EXISTS source text NOT NULL DEFAULT 'app';
ALTER TABLE projects DROP CONSTRAINT IF EXISTS projects_source_check;
ALTER TABLE projects ADD CONSTRAINT projects_source_check CHECK (source IN ('app', 'mcp'));
ALTER TABLE versions DROP CONSTRAINT IF EXISTS versions_source_check;
ALTER TABLE versions ADD CONSTRAINT versions_source_check CHECK (source IN ('app', 'mcp'));
ALTER TABLE tasks DROP CONSTRAINT IF EXISTS tasks_source_check;
ALTER TABLE tasks ADD CONSTRAINT tasks_source_check CHECK (source IN ('app', 'mcp'));
ALTER TABLE history DROP CONSTRAINT IF EXISTS history_source_check;
ALTER TABLE history ADD CONSTRAINT history_source_check CHECK (source IN ('app', 'mcp'));

CREATE TABLE IF NOT EXISTS api_tokens (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES users(id),
  name text NOT NULL,
  token_hash text NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now(),
  last_used_at timestamptz,
  revoked_at timestamptz
);

CREATE TABLE IF NOT EXISTS idempotency (
  user_id uuid NOT NULL,
  key text NOT NULL,
  table_name text NOT NULL,
  row_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, key)
);
