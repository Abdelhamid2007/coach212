-- Bibliothèque de modèles du coach : programmes d'entraînement et plans repas réutilisables.
CREATE TABLE IF NOT EXISTS templates (
  id TEXT PRIMARY KEY,
  coach_id TEXT NOT NULL REFERENCES users(id),
  kind TEXT NOT NULL CHECK (kind IN ('training','nutrition')),
  data TEXT NOT NULL,
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX IF NOT EXISTS idx_templates_coach ON templates(coach_id, kind);
