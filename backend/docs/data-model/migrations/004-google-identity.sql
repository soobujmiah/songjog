-- Migration 004 — central account with Google sign-in
--
-- Added in Songjog (owner direction 2026-12-22): one account per person,
-- Google sign-in first because it costs nothing to run, phone/OTP later.
-- An account must keep at least one verified identifier: a phone number,
-- a Google subject, or both.
--
-- Accounts are linked to Google by the immutable `sub` claim only, never by
-- e-mail address, so an e-mail reused by someone else cannot take over an
-- account. `email` is display/contact data from a verified Google token.
--
-- Forward-only and idempotent, same convention as migrations 001-003.

ALTER TABLE app_user ALTER COLUMN phone_e164 DROP NOT NULL;
ALTER TABLE app_user ADD COLUMN IF NOT EXISTS google_sub TEXT;
ALTER TABLE app_user ADD COLUMN IF NOT EXISTS email TEXT;

CREATE UNIQUE INDEX IF NOT EXISTS app_user_google_sub_key ON app_user (google_sub)
    WHERE google_sub IS NOT NULL;

DO $$ BEGIN
    ALTER TABLE app_user ADD CONSTRAINT app_user_has_identifier
        CHECK (phone_e164 IS NOT NULL OR google_sub IS NOT NULL);
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
