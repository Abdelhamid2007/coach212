-- Analyses de produits Limpide : cache (par code-barres et profil) et compteur par client et par minute
CREATE TABLE limpide_cache (
  key TEXT PRIMARY KEY,
  data TEXT NOT NULL,
  expires_at INTEGER NOT NULL
);
CREATE INDEX idx_limpide_cache_exp ON limpide_cache(expires_at);

CREATE TABLE limpide_usage (
  user_id TEXT NOT NULL,
  minute INTEGER NOT NULL,
  n INTEGER NOT NULL,
  PRIMARY KEY (user_id, minute)
);
