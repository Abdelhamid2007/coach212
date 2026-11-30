-- Réglages de la plateforme Coach212, modifiables par le propriétaire depuis l'app.
-- fee_percent : commission de Coach212 sur les paiements par carte (Stripe Connect), en %.
CREATE TABLE platform_settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);
