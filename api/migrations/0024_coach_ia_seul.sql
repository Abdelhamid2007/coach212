-- Coach212 fonctionne désormais avec le Coach IA seul (plus de coachs humains côté client).
-- Chaque client passe au Coach IA avec toutes ses données. L'historique des liens est gardé
-- dans coach_links (ended_at rempli), ce qui permet de revenir en arrière si besoin.
UPDATE coach_links SET ended_at = datetime('now')
  WHERE ended_at IS NULL AND client_id IN (SELECT id FROM users WHERE role = 'client');
UPDATE users SET coach_id = NULL, coach_mode = 'ia' WHERE role = 'client';
