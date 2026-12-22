-- Migration 008 — an organization's public page
--
-- The owner's direction (Dec 23, 2026): every organization gets, inside
-- Songjog, what its own website would give it. This is the page a person
-- sees when they open a shop, school or hospital in the app or follow its
-- shared link: who they are, where, when they are open, how to reach them.
--
-- One row per organization, written only by its active owners and admins
-- (checked in OrganizationPageService). Nothing shows publicly until the
-- page is published. Contact details here are the organization's own, which
-- its owner chooses to publish.
--
-- Additive, forward-only and idempotent.

CREATE TABLE IF NOT EXISTS organization_page (
    organization_id UUID PRIMARY KEY REFERENCES organization(id) ON DELETE CASCADE,
    tagline         TEXT CHECK (tagline IS NULL OR char_length(tagline) <= 120),
    about           TEXT CHECK (about IS NULL OR char_length(about) <= 4000),
    address         TEXT CHECK (address IS NULL OR char_length(address) <= 500),
    phone           TEXT CHECK (phone IS NULL OR phone ~ '^\+?[0-9 ]{6,20}$'),
    whatsapp        TEXT CHECK (whatsapp IS NULL OR whatsapp ~ '^\+?[0-9 ]{6,20}$'),
    email           TEXT CHECK (email IS NULL OR char_length(email) <= 254),
    opening_hours   TEXT CHECK (opening_hours IS NULL OR char_length(opening_hours) <= 500),
    facebook_url    TEXT CHECK (facebook_url IS NULL OR facebook_url ~ '^https://'),
    map_url         TEXT CHECK (map_url IS NULL OR map_url ~ '^https://'),
    -- Branding: links to images the owner hosts (Google Drive for now) and
    -- the page's colour as #RRGGBB.
    logo_url        TEXT CHECK (logo_url IS NULL OR logo_url ~ '^https://'),
    cover_url       TEXT CHECK (cover_url IS NULL OR cover_url ~ '^https://'),
    theme_color     TEXT CHECK (theme_color IS NULL OR theme_color ~ '^#[0-9A-Fa-f]{6}$'),
    published       BOOLEAN NOT NULL DEFAULT FALSE,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_by      UUID NOT NULL REFERENCES app_user(id)
);

-- Read pattern for discovery: published pages only.
CREATE INDEX IF NOT EXISTS organization_page_published_idx
    ON organization_page (organization_id) WHERE published;
