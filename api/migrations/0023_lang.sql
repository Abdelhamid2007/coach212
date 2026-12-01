-- Langue de l'app choisie par l'utilisateur (Mon compte > Langue) : fr, ar ou en.
-- Le Coach IA et l'analyse des photos de repas répondent dans cette langue.
ALTER TABLE users ADD COLUMN lang TEXT NOT NULL DEFAULT 'fr';
