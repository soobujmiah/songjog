-- Migration 007 — a file link on a lesson
--
-- The owner's choice (Dec 23, 2026): course files live on Google Drive for
-- now, and a lesson carries a link to them, beside any video link. Same
-- https-only rule as video_url. Content is served only to enrolled
-- learners or for preview lessons, by the same read check as the video.
--
-- Additive, forward-only and idempotent.

ALTER TABLE lesson ADD COLUMN IF NOT EXISTS resource_url TEXT;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'lesson_resource_https'
    ) THEN
        ALTER TABLE lesson ADD CONSTRAINT lesson_resource_https
            CHECK (resource_url IS NULL OR resource_url ~ '^https://');
    END IF;
END $$;
