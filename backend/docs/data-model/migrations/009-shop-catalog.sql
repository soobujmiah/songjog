-- 009: what an organization sells online.
--
-- 1. Reference categories every environment needs. Until now they existed
--    only in the devcontainer seed, so a fresh test or production database
--    had none and no seller could publish. Idempotent.
-- 2. organization_page.shop_role_id: the owner links their own seller role,
--    so the public page lists that seller's active listings with an order
--    button. The service checks the role belongs to the person linking it.
-- Additive only.

INSERT INTO category (slug, name_key, is_restricted, requires_dgda_licence) VALUES
    ('grocery',          'category.grocery',          FALSE, FALSE),
    ('electronics',      'category.electronics',      FALSE, FALSE),
    ('home-repair',      'category.home_repair',      FALSE, FALSE),
    ('tailoring',        'category.tailoring',        FALSE, FALSE),
    ('mobile-repair',    'category.mobile_repair',    FALSE, FALSE),
    ('fashion',          'category.fashion',          FALSE, FALSE),
    ('food',             'category.food',             FALSE, FALSE),
    ('household',        'category.household',        FALSE, FALSE),
    ('stationery-print', 'category.stationery_print', FALSE, FALSE),
    ('computer-repair',  'category.computer_repair',  FALSE, FALSE),
    ('agriculture',      'category.agriculture',      FALSE, FALSE),
    ('beauty',           'category.beauty',           FALSE, FALSE),
    ('handicraft',       'category.handicraft',       FALSE, FALSE),
    ('services',         'category.services',         FALSE, FALSE),
    -- Prohibited by DCOG 2021; present so the block path is enforced.
    ('lottery',          'category.lottery',          TRUE,  FALSE),
    ('mlm',              'category.mlm',              TRUE,  FALSE),
    -- Needs a DGDA licence (Phase 3 gate).
    ('pharmacy',         'category.pharmacy',         FALSE, TRUE)
ON CONFLICT (slug) DO NOTHING;

ALTER TABLE organization_page
    ADD COLUMN IF NOT EXISTS shop_role_id UUID REFERENCES role(id) ON DELETE SET NULL;
