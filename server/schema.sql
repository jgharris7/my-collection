-- The online database. Every statement may be run again without harm.

-- One row: what is shared by the whole collection.
CREATE TABLE IF NOT EXISTS state (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  collection_id TEXT NOT NULL,
  version INTEGER NOT NULL DEFAULT 0,      -- of the latest change
  last_number INTEGER NOT NULL DEFAULT 0,  -- highest sequence number given out
  started_by TEXT                          -- the device that uploaded first
);
INSERT OR IGNORE INTO state (id, collection_id)
  VALUES (1, lower(hex(randomblob(16))));

-- Every specimen, mineral, place, setting and so on. The service does not look
-- inside `data`. Deleted records stay, so that other devices learn of it.
CREATE TABLE IF NOT EXISTS record (
  id TEXT PRIMARY KEY NOT NULL,
  kind TEXT NOT NULL,
  version INTEGER NOT NULL,
  base INTEGER NOT NULL,                   -- the version this one replaced
  deleted INTEGER NOT NULL,
  number INTEGER,                          -- sequence number, never reused
  code TEXT,                               -- specimen number, unique
  data TEXT NOT NULL
) WITHOUT ROWID;
CREATE UNIQUE INDEX IF NOT EXISTS record_version ON record (version);
CREATE UNIQUE INDEX IF NOT EXISTS record_number ON record (number)
  WHERE number IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS record_code ON record (code)
  WHERE code IS NOT NULL;

-- Keys and codes are kept only as SHA-256 hashes.
CREATE TABLE IF NOT EXISTS device (
  id TEXT PRIMARY KEY NOT NULL,
  name TEXT NOT NULL,
  key_hash TEXT NOT NULL UNIQUE,
  created INTEGER NOT NULL,
  last_seen INTEGER NOT NULL
) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS pairing (
  code_hash TEXT PRIMARY KEY NOT NULL,
  expires INTEGER NOT NULL
) WITHOUT ROWID;
