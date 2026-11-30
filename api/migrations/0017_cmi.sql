-- Paiement par carte des clients par le CMI (Centre Monétique Interbancaire, Maroc, en dirhams).
-- Chaque coach marocain qui a un contrat CMI avec sa banque renseigne ses identifiants marchand
-- dans l'onglet Paiements. Le client paie sur la page sécurisée du CMI (3D Secure) ; le CMI
-- prévient le serveur (callback signé par la clé de hachage) qui prolonge l'abonnement.
-- La clé de hachage (store key) est chiffrée (AES-GCM, secret CMI_ENCRYPTION_KEY du Worker) :
-- elle n'est jamais stockée en clair ni renvoyée à l'app.

ALTER TABLE coaches ADD COLUMN cmi_client_id TEXT;        -- identifiant marchand CMI (clientid)
ALTER TABLE coaches ADD COLUMN cmi_store_key_enc TEXT;    -- clé de hachage chiffrée
ALTER TABLE coaches ADD COLUMN cmi_mode TEXT;             -- 'test' (plateforme de test CMI) ou 'live'
ALTER TABLE coaches ADD COLUMN cmi_tested_at TEXT;        -- dernier paiement de test réussi
ALTER TABLE coaches ADD COLUMN cmi_updated_at TEXT;

-- Commandes envoyées au CMI (une ligne par tentative). purpose='test' : paiement d'essai du coach,
-- qui ne touche à aucun abonnement.
CREATE TABLE cmi_orders (
  id TEXT PRIMARY KEY,                        -- oid envoyé au CMI
  purpose TEXT NOT NULL DEFAULT 'subscription' CHECK (purpose IN ('subscription','test')),
  client_id TEXT REFERENCES users(id),        -- NULL pour un paiement de test
  coach_id TEXT NOT NULL REFERENCES users(id),
  merchant_id TEXT NOT NULL,                  -- identifiant marchand CMI au moment du paiement
  mode TEXT NOT NULL CHECK (mode IN ('test','live')),
  store_key_enc TEXT,                         -- copie chiffrée de la clé, effacée une fois la commande close
  amount_cents INTEGER NOT NULL,
  currency TEXT NOT NULL DEFAULT 'MAD',
  months INTEGER NOT NULL DEFAULT 1,
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','paid','failed','expired')),
  trans_id TEXT,                              -- TransId renvoyé par le CMI
  proc_code TEXT,                             -- ProcReturnCode (00 = accepté)
  error TEXT,
  payment_id TEXT REFERENCES payments(id),
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  completed_at TEXT
);
CREATE INDEX idx_cmi_orders_client ON cmi_orders(client_id, created_at);
CREATE INDEX idx_cmi_orders_coach ON cmi_orders(coach_id, created_at);
