-- État de forme signalé par le client (fièvre, fatigue…) : alerte pour le coach
CREATE TABLE alerts (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  client_id TEXT NOT NULL REFERENCES users(id),
  coach_id TEXT NOT NULL REFERENCES users(id),
  date TEXT NOT NULL,
  data TEXT NOT NULL,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now')),
  handled_at TEXT,
  UNIQUE (client_id, date)
);
CREATE INDEX idx_alerts_coach ON alerts(coach_id, handled_at);
