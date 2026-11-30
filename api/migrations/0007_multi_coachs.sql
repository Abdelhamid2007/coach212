-- Multi-coachs (SaaS) : chaque coach a son espace, sa marque et son abonnement Coach212.
-- Les données étaient déjà rattachées à un coach (users.coach_id, dishes.coach_id,
-- invites.coach_id, alerts.coach_id) : on ajoute seulement la marque, l'abonnement
-- et le rôle de super-admin.

ALTER TABLE users ADD COLUMN is_admin INTEGER NOT NULL DEFAULT 0;

CREATE TABLE coaches (
  user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  brand_name TEXT,                 -- nom affiché aux clients (sinon le nom du coach)
  accent_color TEXT,               -- couleur d'accent « #RRGGBB » (sinon le vert Coach212)
  logo_key TEXT,                   -- logo dans photo_blobs
  plan TEXT NOT NULL DEFAULT 'essai',
  status TEXT NOT NULL DEFAULT 'essai' CHECK (status IN ('essai', 'actif', 'suspendu')),
  trial_ends_at TEXT,              -- fin de l'essai gratuit (YYYY-MM-DD)
  paid_until TEXT,                 -- abonnement payé jusqu'au (YYYY-MM-DD), vide = sans limite
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);

-- Coachs déjà inscrits : formule « fondateur », active et sans limite (rien ne change pour eux).
INSERT INTO coaches (user_id, plan, status) SELECT id, 'fondateur', 'actif' FROM users WHERE role = 'coach';

-- Le premier coach inscrit (le propriétaire de Coach212) devient super-admin.
UPDATE users SET is_admin = 1
WHERE id = (SELECT id FROM users WHERE role = 'coach' ORDER BY created_at, id LIMIT 1);
