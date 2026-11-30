-- Coach IA expert : bilan du vendredi avec photos, % de masse grasse estimé, charges d'entraînement.
--
-- users.ai_photo_consent : NULL (jamais demandé), 0 (refusé), 1 (le client accepte que l'IA analyse ses photos).
ALTER TABLE users ADD COLUMN ai_photo_consent INTEGER;

-- Évaluation de la semaine (% de masse grasse estimé sur photos, comparaison des photos, résumé entraînement)
-- et charges d'entraînement avant / après (pour annuler un ajustement).
ALTER TABLE ai_adjustments ADD COLUMN assessment TEXT;
ALTER TABLE ai_adjustments ADD COLUMN loads_before TEXT;
ALTER TABLE ai_adjustments ADD COLUMN loads_after TEXT;
