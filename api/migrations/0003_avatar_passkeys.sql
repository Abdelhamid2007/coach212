-- Photo de profil (visage) et connexion par empreinte / visage (passkeys WebAuthn)
ALTER TABLE users ADD COLUMN avatar_key TEXT;

CREATE TABLE passkeys (
  id TEXT PRIMARY KEY,              -- identifiant de la clé (base64url)
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  public_key BLOB NOT NULL,
  counter INTEGER NOT NULL DEFAULT 0,
  transports TEXT,
  device TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  last_used_at TEXT
);
CREATE INDEX idx_passkeys_user ON passkeys(user_id);

CREATE TABLE webauthn_challenges (
  id TEXT PRIMARY KEY,
  user_id TEXT,
  challenge TEXT NOT NULL,
  expires_at INTEGER NOT NULL
);
