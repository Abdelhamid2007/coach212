-- Calories d'après une photo : nombre d'analyses par client et par jour (limite de coût de l'API).
-- La photo elle-même n'est pas gardée.
CREATE TABLE food_photo_usage (
  user_id TEXT NOT NULL,
  day TEXT NOT NULL,
  n INTEGER NOT NULL,
  PRIMARY KEY (user_id, day)
);
