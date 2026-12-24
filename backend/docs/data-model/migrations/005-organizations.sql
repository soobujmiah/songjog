-- Migration 005 — organizations and memberships (one account, many roles)
--
-- Added in Songjog. One person has one app_user account and can belong to
-- many organizations (school, shop, hospital, association...) in different
-- roles at once: owner of one, student of another, customer of a third.
-- Authority always comes from an ACTIVE membership row checked on the
-- server, never from a role chosen in the client (docs/adr/0001 in the
-- Songjog root documentation).
--
-- Joining uses an organization join code: the request is created as
-- `pending` and only an active owner/admin of that organization can approve
-- it. A join code alone grants nothing.
--
-- Forward-only and idempotent.

CREATE TABLE IF NOT EXISTS organization (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            TEXT NOT NULL CHECK (char_length(btrim(name)) BETWEEN 1 AND 200),
    org_type        TEXT NOT NULL CHECK (org_type ~ '^[a-zA-Z]{2,40}$'),
    owner_user_id   UUID NOT NULL REFERENCES app_user(id),
    join_code       TEXT NOT NULL UNIQUE CHECK (join_code ~ '^[A-Z2-9]{8}$'),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS membership (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    organization_id  UUID NOT NULL REFERENCES organization(id) ON DELETE RESTRICT,
    user_id          UUID NOT NULL REFERENCES app_user(id),
    role             TEXT NOT NULL CHECK (role IN (
                         'owner', 'admin', 'staff', 'teacher',
                         'student', 'guardian', 'member', 'patient', 'customer')),
    status           TEXT NOT NULL CHECK (status IN ('pending', 'active', 'rejected', 'removed')),
    requested_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    decided_at       TIMESTAMPTZ,
    decided_by       UUID REFERENCES app_user(id),
    CONSTRAINT membership_unique UNIQUE (organization_id, user_id),
    CONSTRAINT membership_decision_recorded
        CHECK (status = 'pending' OR decided_at IS NOT NULL)
);

CREATE INDEX IF NOT EXISTS membership_user_idx ON membership (user_id);
CREATE INDEX IF NOT EXISTS membership_org_status_idx ON membership (organization_id, status);
