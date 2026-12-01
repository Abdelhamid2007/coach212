-- Parrainage : chaque client a un code ; un ami qui s'inscrit avec ce code donne des jours
-- de Coach IA offerts aux deux (utilisés par l'abonnement).
ALTER TABLE users ADD COLUMN referral_code TEXT;
ALTER TABLE users ADD COLUMN referred_by TEXT;
ALTER TABLE users ADD COLUMN bonus_days INTEGER NOT NULL DEFAULT 0;
CREATE UNIQUE INDEX idx_users_referral_code ON users(referral_code);
