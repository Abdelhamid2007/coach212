-- Tableau de bord du propriétaire : coût de l'IA par client et blocage de comptes.
CREATE TABLE ai_usage (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id TEXT NOT NULL,
  kind TEXT NOT NULL,            -- chat | photo | coach
  model TEXT NOT NULL,
  input_tokens INTEGER NOT NULL DEFAULT 0,
  output_tokens INTEGER NOT NULL DEFAULT 0,
  cost_micros INTEGER NOT NULL DEFAULT 0, -- coût estimé en millionièmes de dollar
  day TEXT NOT NULL,
  created_at TEXT NOT NULL
);
CREATE INDEX idx_ai_usage_user_day ON ai_usage(user_id, day);
CREATE INDEX idx_ai_usage_day ON ai_usage(day);

ALTER TABLE users ADD COLUMN blocked_at TEXT;
ALTER TABLE users ADD COLUMN blocked_reason TEXT;
