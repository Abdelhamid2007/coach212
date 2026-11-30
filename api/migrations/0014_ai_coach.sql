-- Coach IA : chaque semaine, l'IA (API Claude) relit les données du client et ajuste
-- directement ses cibles nutritionnelles (calories, protéines, lipides, glucides, structure des repas).
--
-- users.ai_coach : 'off' (par défaut) ou 'auto', choisi par le coach humain pour chacun de ses clients.
-- Un client sans coach humain (users.coach_id IS NULL, voir la marketplace) est toujours suivi par l'IA.
ALTER TABLE users ADD COLUMN ai_coach TEXT NOT NULL DEFAULT 'off';

-- Historique visible des analyses : ce qui a changé, pourquoi, et les garde-fous appliqués.
CREATE TABLE ai_adjustments (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id TEXT NOT NULL REFERENCES users(id),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  -- cron (analyse hebdomadaire automatique) ou manual (bouton « Analyser maintenant »)
  trigger TEXT NOT NULL,
  -- applied (plan modifié), kept (plan gardé), skipped (pas assez de données ou santé), error, reverted (annulé)
  status TEXT NOT NULL,
  before_targets TEXT,
  after_targets TEXT,
  reason TEXT NOT NULL,
  message TEXT,
  guards TEXT,
  model TEXT
);
CREATE INDEX idx_ai_adjustments_user ON ai_adjustments(user_id, id);
