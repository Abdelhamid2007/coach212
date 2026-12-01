-- Rappels sur le site et l'iPhone (notifications web push) : abonnements du navigateur
-- et rappels à envoyer (calculés par l'app, envoyés par la tâche planifiée).
CREATE TABLE push_subs (
  endpoint TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  p256dh TEXT NOT NULL,
  auth TEXT NOT NULL,
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX idx_push_subs_user ON push_subs(user_id);

CREATE TABLE push_queue (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id TEXT NOT NULL,
  at TEXT NOT NULL,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  kind TEXT NOT NULL DEFAULT '',
  sent INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX idx_push_queue_due ON push_queue(sent, at);
CREATE INDEX idx_push_queue_user ON push_queue(user_id, sent);
