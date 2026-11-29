-- Invitation : nom et numéro WhatsApp du client invité
ALTER TABLE invites ADD COLUMN client_name TEXT;
ALTER TABLE invites ADD COLUMN phone TEXT;
