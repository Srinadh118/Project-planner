ALTER TABLE versions ADD COLUMN created_at timestamptz;

UPDATE versions
SET created_at = updated_at
WHERE created_at IS NULL;

ALTER TABLE versions ALTER COLUMN created_at SET NOT NULL;
