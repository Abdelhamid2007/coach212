-- Identifiants : changement de nom, d'email et de mot de passe, mot de passe oublié.
-- session_version : augmentée à chaque changement de mot de passe, les anciens jetons (autres appareils) ne servent plus.
ALTER TABLE users ADD COLUMN session_version INTEGER NOT NULL DEFAULT 0;
-- Code de secours personnel (haché comme un mot de passe), à usage unique.
ALTER TABLE users ADD COLUMN recovery_hash TEXT;

-- Mot de passe oublié : une ligne par compte. Le coach (ou le propriétaire de Coach212) voit la demande
-- et envoie un code à usage unique, valable 24 h, par WhatsApp.
CREATE TABLE password_resets (
  user_id TEXT PRIMARY KEY REFERENCES users(id),
  requested_at TEXT,                      -- demande en attente (NULL une fois le code envoyé)
  code_hash TEXT,                         -- code envoyé (haché)
  issued_by TEXT,
  expires_at INTEGER,                     -- ms
  attempts INTEGER NOT NULL DEFAULT 0     -- essais ratés : le code est annulé au 5e
);
