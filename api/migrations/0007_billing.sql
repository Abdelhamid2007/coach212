-- Abonnements des clients : formules du coach, abonnement de chaque client, paiements.
-- Les montants sont en centimes (MAD par défaut), prêts pour une passerelle (CMI, Stripe).

-- Réglages de facturation du coach
CREATE TABLE billing_settings (
  coach_id TEXT PRIMARY KEY REFERENCES users(id),
  instructions TEXT NOT NULL DEFAULT '',      -- comment payer : RIB, numéro, espèces à la salle…
  grace_days INTEGER NOT NULL DEFAULT 3,      -- jours de tolérance après l'échéance
  reminders INTEGER NOT NULL DEFAULT 1,       -- relances automatiques dans la messagerie
  auto_suspend INTEGER NOT NULL DEFAULT 1,    -- accès coupé après la tolérance
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);

-- Formules proposées par le coach (ex. « Suivi complet », 400 MAD / mois)
CREATE TABLE billing_plans (
  id TEXT PRIMARY KEY,
  coach_id TEXT NOT NULL REFERENCES users(id),
  name TEXT NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  price_cents INTEGER NOT NULL,
  currency TEXT NOT NULL DEFAULT 'MAD',
  months INTEGER NOT NULL DEFAULT 1,
  active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX idx_billing_plans_coach ON billing_plans(coach_id, active);

-- Abonnement d'un client (un seul à la fois). Sans ligne ici, l'accès est libre.
CREATE TABLE subscriptions (
  client_id TEXT PRIMARY KEY REFERENCES users(id),
  coach_id TEXT NOT NULL REFERENCES users(id),
  plan_id TEXT REFERENCES billing_plans(id),
  plan_name TEXT NOT NULL,
  price_cents INTEGER NOT NULL,
  currency TEXT NOT NULL DEFAULT 'MAD',
  months INTEGER NOT NULL DEFAULT 1,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','suspended')),
  start_date TEXT NOT NULL,
  paid_until TEXT NOT NULL,                   -- dernier jour couvert (inclus)
  reminder_key TEXT,                          -- dernière relance envoyée (évite les doublons)
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX idx_subscriptions_coach ON subscriptions(coach_id);

-- Paiements : saisis par le coach, déclarés par le client, ou plus tard reçus d'une passerelle.
CREATE TABLE payments (
  id TEXT PRIMARY KEY,
  client_id TEXT NOT NULL REFERENCES users(id),
  coach_id TEXT NOT NULL REFERENCES users(id),
  amount_cents INTEGER NOT NULL,
  currency TEXT NOT NULL DEFAULT 'MAD',
  method TEXT NOT NULL,                       -- virement, especes, cmi, stripe, autre
  status TEXT NOT NULL CHECK (status IN ('paid','pending','rejected','cancelled')),
  provider TEXT NOT NULL DEFAULT 'manual',    -- manual, cmi, stripe…
  provider_ref TEXT,                          -- référence de virement ou identifiant de la passerelle
  months INTEGER NOT NULL DEFAULT 1,
  period_start TEXT,
  period_end TEXT,
  prev_paid_until TEXT,                       -- pour annuler une saisie par erreur
  note TEXT NOT NULL DEFAULT '',
  created_by TEXT NOT NULL,                   -- coach, client, gateway
  paid_at TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX idx_payments_client ON payments(client_id, created_at);
CREATE INDEX idx_payments_coach ON payments(coach_id, status);
CREATE UNIQUE INDEX idx_payments_provider_ref ON payments(provider, provider_ref) WHERE provider <> 'manual' AND provider_ref IS NOT NULL;
