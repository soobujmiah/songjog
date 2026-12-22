-- Migration 003 — LMS: courses, lessons, enrollment, progress
--
-- Added in Songjog (not part of the original Sobkichu schema). Design:
-- ../../../docs/implementation/EDUCATION_AND_LMS_ARCHITECTURE.md
--
-- Rules enforced here as the last line of defence (ADR-0005), with the
-- service layer as the primary check:
--   * A published course always records when it was published.
--   * Lesson positions are unique per course; video lessons carry a URL and
--     text lessons carry a body.
--   * One enrollment per learner per course; progress rows are unique per
--     enrollment and lesson, so marking a lesson twice cannot double count.
--   * Prices are integer poisha and never negative. Paid enrollment is not
--     possible until a payment provider is chosen (service rule); price is
--     stored so catalogue display stays honest.
--
-- Forward-only and idempotent, same convention as migrations 001-002.

DO $$ BEGIN
    CREATE TYPE course_status AS ENUM ('draft', 'published', 'archived');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
    CREATE TYPE lesson_kind AS ENUM ('text', 'video');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
    CREATE TYPE enrollment_status AS ENUM ('active', 'completed', 'cancelled');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS course (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_user_id  UUID NOT NULL REFERENCES app_user(id),
    title          TEXT NOT NULL CHECK (char_length(btrim(title)) BETWEEN 1 AND 200),
    summary        TEXT CHECK (summary IS NULL OR char_length(summary) <= 4000),
    category       TEXT CHECK (category IS NULL OR char_length(category) <= 80),
    level          TEXT CHECK (level IS NULL OR level IN ('beginner', 'intermediate', 'advanced')),
    language       language_code NOT NULL DEFAULT 'bn',
    price_poisha   BIGINT NOT NULL DEFAULT 0 CHECK (price_poisha >= 0),
    status         course_status NOT NULL DEFAULT 'draft',
    published_at   TIMESTAMPTZ,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT course_published_has_timestamp
        CHECK (status <> 'published' OR published_at IS NOT NULL)
);

CREATE INDEX IF NOT EXISTS course_owner_idx ON course (owner_user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS course_published_idx ON course (published_at DESC) WHERE status = 'published';

CREATE TABLE IF NOT EXISTS lesson (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    course_id         UUID NOT NULL REFERENCES course(id) ON DELETE RESTRICT,
    position          INTEGER NOT NULL CHECK (position > 0),
    title             TEXT NOT NULL CHECK (char_length(btrim(title)) BETWEEN 1 AND 200),
    kind              lesson_kind NOT NULL,
    body              TEXT CHECK (body IS NULL OR char_length(body) <= 100000),
    video_url         TEXT CHECK (video_url IS NULL OR video_url ~ '^https://'),
    duration_minutes  INTEGER CHECK (duration_minutes IS NULL OR duration_minutes BETWEEN 1 AND 1440),
    is_preview        BOOLEAN NOT NULL DEFAULT false,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT lesson_position_unique UNIQUE (course_id, position),
    CONSTRAINT lesson_video_has_url CHECK (kind <> 'video' OR video_url IS NOT NULL),
    CONSTRAINT lesson_text_has_body CHECK (kind <> 'text' OR body IS NOT NULL)
);

CREATE TABLE IF NOT EXISTS enrollment (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    course_id     UUID NOT NULL REFERENCES course(id) ON DELETE RESTRICT,
    user_id       UUID NOT NULL REFERENCES app_user(id),
    status        enrollment_status NOT NULL DEFAULT 'active',
    enrolled_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    completed_at  TIMESTAMPTZ,
    CONSTRAINT enrollment_unique UNIQUE (course_id, user_id),
    CONSTRAINT enrollment_completed_has_timestamp
        CHECK (status <> 'completed' OR completed_at IS NOT NULL)
);

CREATE INDEX IF NOT EXISTS enrollment_user_idx ON enrollment (user_id, enrolled_at DESC);

CREATE TABLE IF NOT EXISTS lesson_progress (
    enrollment_id  UUID NOT NULL REFERENCES enrollment(id) ON DELETE CASCADE,
    lesson_id      UUID NOT NULL REFERENCES lesson(id) ON DELETE RESTRICT,
    completed_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (enrollment_id, lesson_id)
);
