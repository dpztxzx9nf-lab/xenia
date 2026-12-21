-- Additive migration for the accounts database. Do not apply to the relay database.
CREATE TABLE IF NOT EXISTS party_chat (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  leader TEXT NOT NULL,
  epoch INTEGER NOT NULL,
  sender TEXT NOT NULL,
  body TEXT NOT NULL,
  sent INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS party_chat_scope ON party_chat(leader, epoch, id);
CREATE INDEX IF NOT EXISTS party_chat_expiry ON party_chat(sent);


-- One global feed for all authenticated players.
CREATE TABLE IF NOT EXISTS global_chat (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  sender TEXT NOT NULL,
  body TEXT NOT NULL,
  sent INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS global_chat_expiry ON global_chat(sent);

-- Random stable chat-only identities, not public account identifiers.
CREATE TABLE IF NOT EXISTS chat_aliases (
  account TEXT PRIMARY KEY,
  alias TEXT NOT NULL UNIQUE
);
INSERT OR IGNORE INTO chat_aliases (account, alias)
SELECT sender, lower(hex(randomblob(16))) FROM
  (SELECT sender FROM party_chat UNION SELECT sender FROM global_chat);

-- Private moderation queue; no client read endpoint.
CREATE TABLE IF NOT EXISTS chat_reports (
  channel TEXT NOT NULL CHECK(channel IN ('party', 'global')),
  reporter TEXT NOT NULL,
  reason TEXT NOT NULL CHECK(reason IN ('harassment', 'spam', 'other')),
  received INTEGER NOT NULL,
  message_id INTEGER NOT NULL,
  sender TEXT NOT NULL,
  body TEXT NOT NULL,
  sent INTEGER NOT NULL,
  PRIMARY KEY(channel, reporter, message_id)
);
CREATE INDEX IF NOT EXISTS chat_reports_expiry ON chat_reports(received);
