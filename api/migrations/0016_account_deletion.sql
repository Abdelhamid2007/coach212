-- Suppression de compte par l'utilisateur (obligatoire pour Google Play, loi 09-08 / RGPD).
-- Les données du compte sont effacées ; la ligne users reste vide et anonyme (email remplacé,
-- nom vide, mot de passe impossible) pour que les paiements déjà encaissés par le coach
-- (obligation comptable) et les avis laissés restent cohérents sans aucune donnée personnelle.
ALTER TABLE users ADD COLUMN deleted_at TEXT;

-- Avis à afficher une fois dans l'app : « Ton coach a fermé son compte », « Un client a supprimé son compte ».
CREATE TABLE notices (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id TEXT NOT NULL REFERENCES users(id),
  kind TEXT NOT NULL,
  body TEXT NOT NULL,
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX idx_notices_user ON notices(user_id, id);
