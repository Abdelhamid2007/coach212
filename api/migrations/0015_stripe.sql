-- Paiement en ligne des clients par Stripe Connect.
-- Chaque coach qui le souhaite relie son propre compte Stripe (compte « Standard ») : les clients
-- paient directement le coach par Stripe Checkout. Coach212 ne prend pas de commission pour
-- l'instant (variable PLATFORM_FEE_PERCENT, 0 par défaut).

ALTER TABLE coaches ADD COLUMN stripe_account_id TEXT;              -- acct_… (compte Stripe du coach)
ALTER TABLE coaches ADD COLUMN stripe_charges_enabled INTEGER NOT NULL DEFAULT 0;  -- Stripe a validé le compte : paiements possibles
ALTER TABLE coaches ADD COLUMN stripe_details_submitted INTEGER NOT NULL DEFAULT 0;
ALTER TABLE coaches ADD COLUMN stripe_country TEXT;
ALTER TABLE coaches ADD COLUMN stripe_updated_at TEXT;
CREATE UNIQUE INDEX idx_coaches_stripe ON coaches(stripe_account_id) WHERE stripe_account_id IS NOT NULL;

-- Sessions de paiement Stripe Checkout créées pour un client (une ligne par tentative).
CREATE TABLE stripe_checkouts (
  id TEXT PRIMARY KEY,                        -- cs_… (identifiant de la session Stripe)
  client_id TEXT NOT NULL REFERENCES users(id),
  coach_id TEXT NOT NULL REFERENCES users(id),
  account_id TEXT NOT NULL,                   -- compte Stripe du coach au moment du paiement
  amount_cents INTEGER NOT NULL,
  currency TEXT NOT NULL DEFAULT 'MAD',
  months INTEGER NOT NULL DEFAULT 1,
  fee_cents INTEGER NOT NULL DEFAULT 0,       -- commission Coach212 (0 pour l'instant)
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','paid','failed','expired')),
  payment_id TEXT REFERENCES payments(id),
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  completed_at TEXT
);
CREATE INDEX idx_stripe_checkouts_client ON stripe_checkouts(client_id, created_at);
