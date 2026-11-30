-- Page de vente publique du coach (vitrine) et demandes d'inscription reçues par le questionnaire
CREATE TABLE coach_pages (
  coach_id TEXT PRIMARY KEY REFERENCES users(id),
  slug TEXT NOT NULL UNIQUE,
  data TEXT NOT NULL,
  published INTEGER NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE leads (
  id TEXT PRIMARY KEY,
  coach_id TEXT NOT NULL REFERENCES users(id),
  name TEXT NOT NULL,
  phone TEXT NOT NULL,
  email TEXT,
  data TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'new' CHECK (status IN ('new','accepted','declined')),
  invite_code TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  handled_at TEXT
);
CREATE INDEX idx_leads_coach ON leads(coach_id, status, created_at);
