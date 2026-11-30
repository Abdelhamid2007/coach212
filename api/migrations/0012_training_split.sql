-- Système d'entraînement choisi par le coach pour chaque client :
-- auto (selon le nombre de séances, comportement d'origine), pplArms (Push / Pull / Legs + Bras),
-- ppl (Push / Pull / Legs), upperLower (haut / bas du corps), broSplit (un muscle par jour).
-- Les clients existants restent en « auto » : rien ne change pour eux tant que le coach ne choisit pas.
ALTER TABLE users ADD COLUMN training_split TEXT NOT NULL DEFAULT 'auto';
