-- Marketplace : le client choisit le Coach IA ou un coach humain dans l'annuaire, et note son coach.

-- Mode de suivi d'un client sans coach humain : 'ia' = suivi par le Coach IA (choix fait),
-- NULL = pas encore choisi (écran « Choisis ton coach »). Un client avec coach_id garde son coach.
ALTER TABLE users ADD COLUMN coach_mode TEXT;

-- Profil annuaire du coach.
ALTER TABLE coaches ADD COLUMN listed INTEGER NOT NULL DEFAULT 0;          -- le coach veut apparaître dans l'annuaire
ALTER TABLE coaches ADD COLUMN listing TEXT;                               -- JSON : spécialités, langues, en ligne/présentiel
ALTER TABLE coaches ADD COLUMN hidden_by_admin INTEGER NOT NULL DEFAULT 0; -- masqué par le propriétaire de Coach212

-- Historique des suivis client/coach (qui peut noter qui, et depuis combien de temps).
CREATE TABLE coach_links (
  id TEXT PRIMARY KEY,
  client_id TEXT NOT NULL REFERENCES users(id),
  coach_id TEXT NOT NULL REFERENCES users(id),
  source TEXT NOT NULL DEFAULT 'invitation',  -- invitation, annuaire
  started_at TEXT NOT NULL DEFAULT (datetime('now')),
  ended_at TEXT
);
CREATE INDEX idx_coach_links_client ON coach_links(client_id, coach_id);
CREATE INDEX idx_coach_links_coach ON coach_links(coach_id);
-- Clients déjà rattachés : le suivi commence à la création de leur compte.
INSERT INTO coach_links (id, client_id, coach_id, started_at)
  SELECT lower(hex(randomblob(16))), id, coach_id, created_at FROM users WHERE role='client' AND coach_id IS NOT NULL;

-- Avis vérifiés : un par client et par coach, modifiable.
CREATE TABLE reviews (
  id TEXT PRIMARY KEY,
  coach_id TEXT NOT NULL REFERENCES users(id),
  client_id TEXT NOT NULL REFERENCES users(id),
  rating INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 5),
  comment TEXT NOT NULL DEFAULT '',
  followed_days INTEGER NOT NULL DEFAULT 0,
  reply TEXT,
  reply_at TEXT,
  reported_at TEXT,
  report_reason TEXT,
  hidden INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now')),
  UNIQUE (coach_id, client_id)
);
CREATE INDEX idx_reviews_coach ON reviews(coach_id, hidden);

-- Demandes envoyées depuis l'app (annuaire) : liées au compte du client.
ALTER TABLE leads ADD COLUMN client_id TEXT REFERENCES users(id);
ALTER TABLE leads ADD COLUMN source TEXT NOT NULL DEFAULT 'page';
CREATE INDEX idx_leads_client ON leads(client_id, status);
