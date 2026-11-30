-- Messages vocaux dans la conversation coach ↔ client.
-- Le son est gardé dans photo_blobs (D1, gratuit) ; le message garde sa clé, son type et sa durée.
ALTER TABLE messages ADD COLUMN media_key TEXT;
ALTER TABLE messages ADD COLUMN media_type TEXT;
ALTER TABLE messages ADD COLUMN duration_ms INTEGER;
