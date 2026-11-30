-- Abonnement Coach212 payé par carte par les coachs (Stripe sur le compte plateforme, ou CMI de la plateforme).
-- Les réglages (commission, prix des formules, contrat CMI de la plateforme) vont dans platform_settings (0018).

CREATE TABLE coach_plan_orders (
  id TEXT PRIMARY KEY,                        -- cs_… (Stripe) ou oid envoyé au CMI
  provider TEXT NOT NULL CHECK (provider IN ('stripe','cmi')),
  coach_id TEXT NOT NULL REFERENCES users(id),
  plan TEXT NOT NULL,
  months INTEGER NOT NULL DEFAULT 1,
  amount_cents INTEGER NOT NULL,
  currency TEXT NOT NULL DEFAULT 'MAD',
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','paid','failed','expired')),
  mode TEXT,                                  -- CMI : 'test' ou 'live'
  merchant_id TEXT,                           -- CMI : identifiant marchand au moment du paiement
  store_key_enc TEXT,                         -- CMI : copie chiffrée de la clé, effacée une fois la commande close
  provider_ref TEXT,                          -- TransId CMI ou PaymentIntent Stripe
  error TEXT,
  paid_until TEXT,                            -- échéance obtenue grâce à ce paiement
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  completed_at TEXT
);
CREATE INDEX idx_coach_plan_orders_coach ON coach_plan_orders(coach_id, created_at);
CREATE INDEX idx_coach_plan_orders_status ON coach_plan_orders(status, completed_at);
