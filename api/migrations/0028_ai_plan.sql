-- Abonnement Coach IA des clients : essai gratuit à partir de ai_trial_start (jours offerts du parrainage
-- en plus), puis accès payé jusqu'à ai_paid_until (inclus). Les clients déjà inscrits commencent leur essai aujourd'hui.
ALTER TABLE users ADD COLUMN ai_trial_start TEXT;
ALTER TABLE users ADD COLUMN ai_paid_until TEXT;
UPDATE users SET ai_trial_start = date('now') WHERE role = 'client';
