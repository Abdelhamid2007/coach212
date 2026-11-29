-- Stockage des photos dans D1 (sans R2). Photos compressées côté app (< 1,5 Mo).
CREATE TABLE photo_blobs (
  key TEXT PRIMARY KEY,
  content_type TEXT NOT NULL,
  data BLOB NOT NULL
);
