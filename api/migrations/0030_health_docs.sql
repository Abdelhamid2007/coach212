-- Import d'un test InBody ou d'analyses médicales : nombre de lectures par client et par jour (coût de l'IA).
-- Le document n'est jamais gardé : seules les valeurs validées par le client vont dans records (kind 'healthdoc').
CREATE TABLE health_doc_usage (
  user_id TEXT NOT NULL,
  day TEXT NOT NULL,
  n INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, day)
);
