-- Coach212 : schéma initial
CREATE TABLE users (
  id TEXT PRIMARY KEY,
  email TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  pass_hash TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('coach','client')),
  coach_id TEXT REFERENCES users(id),
  health_consent INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX idx_users_coach ON users(coach_id);

CREATE TABLE invites (
  code TEXT PRIMARY KEY,
  coach_id TEXT NOT NULL REFERENCES users(id),
  used_by TEXT REFERENCES users(id),
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);

-- Profil (formulaire d'accueil), stocké en JSON
CREATE TABLE profiles (
  user_id TEXT PRIMARY KEY REFERENCES users(id),
  data TEXT NOT NULL,
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);

-- Enregistrements génériques : measurement, daylog, food, checkin, session, photo
CREATE TABLE records (
  user_id TEXT NOT NULL REFERENCES users(id),
  kind TEXT NOT NULL,
  id TEXT NOT NULL,
  date TEXT NOT NULL,
  data TEXT NOT NULL,
  updated_at TEXT NOT NULL DEFAULT (datetime('now')),
  PRIMARY KEY (user_id, kind, id)
);
CREATE INDEX idx_records_date ON records(user_id, kind, date);

-- Plans assignés par le coach : nutrition, training, targets
CREATE TABLE plans (
  user_id TEXT NOT NULL REFERENCES users(id),
  kind TEXT NOT NULL,
  data TEXT NOT NULL,
  updated_at TEXT NOT NULL DEFAULT (datetime('now')),
  PRIMARY KEY (user_id, kind)
);

-- Plats créés par le coach
CREATE TABLE dishes (
  id TEXT PRIMARY KEY,
  coach_id TEXT NOT NULL REFERENCES users(id),
  data TEXT NOT NULL,
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE messages (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  from_id TEXT NOT NULL REFERENCES users(id),
  to_id TEXT NOT NULL REFERENCES users(id),
  body TEXT NOT NULL,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  read_at TEXT
);
CREATE INDEX idx_messages_pair ON messages(from_id, to_id, id);
