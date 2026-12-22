-- Migration 006 — manual KYC review by platform admins
--
-- Compliance row touched: K1 (docs/compliance/compliance-matrix.md).
-- The owner chose manual review (Dec 23, 2026): a platform admin looks at a
-- merchant's NID submission and approves or rejects it. No automated NID
-- register check exists yet; one can be added beside this later.
--
-- Who is an admin is NOT stored here. It comes from deployment config
-- (PLATFORM_ADMIN_USER_IDS), so nobody can make themselves an admin through
-- the API.
--
-- Every decision is an append-only EVENT, like order_status_event and
-- kyc_submission: a later re-review must never erase who decided what
-- earlier, or why.
--
-- Forward-only and idempotent, same convention as migrations 001-005.

CREATE TABLE IF NOT EXISTS kyc_decision (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    role_id          UUID NOT NULL REFERENCES role(id) ON DELETE CASCADE,
    -- The submission that was looked at, so the decision can be tied to the
    -- exact documents. Nullable only because older rows may predate it.
    submission_id    UUID REFERENCES kyc_submission(id) ON DELETE SET NULL,
    decision         verification_status NOT NULL,
    reviewer_user_id UUID NOT NULL REFERENCES app_user(id),
    -- i18n key, never free text: the merchant sees the reason in Bangla.
    reason_key       TEXT,
    decided_at       TIMESTAMPTZ NOT NULL DEFAULT now(),

    CONSTRAINT kyc_decision_final CHECK (decision IN ('verified', 'rejected')),
    CONSTRAINT kyc_decision_reject_has_reason
        CHECK (decision = 'verified' OR reason_key IS NOT NULL)
);

CREATE INDEX IF NOT EXISTS kyc_decision_role_idx
    ON kyc_decision (role_id, decided_at DESC);

-- Read pattern for the review queue: pending roles, oldest first.
CREATE INDEX IF NOT EXISTS role_kyc_pending_idx
    ON role (created_at) WHERE kyc_status = 'pending';
