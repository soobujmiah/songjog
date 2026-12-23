/**
 * Organization pages — INTEGRATION test against real PostgreSQL
 * (migration 008).
 *
 * Proves the page upsert, partial updates, publishing, search with LIKE
 * wildcards escaped, and that the schema refuses plain-http links and bad
 * colours even if the service were bypassed.
 *
 * Skips itself when DATABASE_URL is absent. CI always provides one.
 */

import { randomInt } from 'node:crypto';

import { Pool } from 'pg';

import { PgUnitOfWork } from '../src/common/database/pg-unit-of-work';
import { RateLimitDecision, RateLimiter } from '../src/common/rate-limit/rate-limiter';
import { OrganizationPageRepository } from '../src/organization/organization-page.repository';
import { OrganizationPageService } from '../src/organization/organization-page.service';
import { OrganizationRepository } from '../src/organization/organization.repository';
import { OrganizationService } from '../src/organization/organization.service';

const DATABASE_URL = process.env.DATABASE_URL;
const describeIfDb = DATABASE_URL ? describe : describe.skip;

class AllowAll implements RateLimiter {
  async hit(): Promise<RateLimitDecision> {
    return { allowed: true, remaining: 99, resetSeconds: 0 };
  }
}

describeIfDb('Organization pages against real PostgreSQL', () => {
  let pool: Pool;
  let orgs: OrganizationService;
  let pages: OrganizationPageService;
  const users: string[] = [];
  const orgIds: string[] = [];

  async function newUser(): Promise<string> {
    const phone = `+88019${String(randomInt(0, 99_999_999)).padStart(8, '0')}`;
    const result = await pool.query<{ id: string }>(
      `INSERT INTO app_user (phone_e164, display_name)
       VALUES ($1, 'পরীক্ষা') RETURNING id`,
      [phone],
    );
    users.push(result.rows[0].id);
    return result.rows[0].id;
  }

  beforeAll(() => {
    pool = new Pool({ connectionString: DATABASE_URL });
    const store = new OrganizationRepository(pool, new PgUnitOfWork(pool));
    orgs = new OrganizationService(store, new AllowAll());
    pages = new OrganizationPageService(store, new OrganizationPageRepository(pool));
  });

  afterAll(async () => {
    if (orgIds.length > 0) {
      await pool.query(`DELETE FROM organization_page WHERE organization_id = ANY($1::uuid[])`, [
        orgIds,
      ]);
      await pool.query(`DELETE FROM membership WHERE organization_id = ANY($1::uuid[])`, [
        orgIds,
      ]);
      await pool.query(`DELETE FROM organization WHERE id = ANY($1::uuid[])`, [orgIds]);
    }
    if (users.length > 0) {
      await pool.query(`DELETE FROM app_user WHERE id = ANY($1::uuid[])`, [users]);
    }
    await pool?.end();
  });

  it('saves, updates in parts, publishes and finds a page', async () => {
    const owner = await newUser();
    const unique = `পাতা-${randomInt(0, 1_000_000)}`;
    const created = await orgs.create(owner, `${unique} 100% খাঁটি দোকান`, 'generalShop');
    orgIds.push(created.organization.id);
    const id = created.organization.id;

    await pages.update(owner, id, {
      tagline: 'খাঁটি পণ্য, ন্যায্য দাম',
      address: 'চকবাজার, চট্টগ্রাম',
      themeColor: '#0F766E',
      logoUrl: 'https://drive.example/logo.png',
    });
    await pages.update(owner, id, { phone: '+880 1811 000000', published: true });

    const page = await pages.page(id, null);
    expect(page).toMatchObject({
      tagline: 'খাঁটি পণ্য, ন্যায্য দাম',
      address: 'চকবাজার, চট্টগ্রাম',
      phone: '+880 1811 000000',
      themeColor: '#0F766E',
      published: true,
      canEdit: false,
    });

    const found = await pages.search(`${unique} 100%`);
    expect(found.map((listing) => listing.organizationId)).toEqual([id]);
    // A literal % in the query must not act as a wildcard.
    expect(await pages.search(`${unique} 1%0`)).toEqual([]);
  });

  it('schema refuses http links and bad colours', async () => {
    const owner = await newUser();
    const created = await orgs.create(owner, 'স্কিমা পরীক্ষা', 'school');
    orgIds.push(created.organization.id);
    await expect(
      pool.query(
        `INSERT INTO organization_page (organization_id, cover_url, updated_by)
         VALUES ($1, 'http://x.example/c.png', $2)`,
        [created.organization.id, owner],
      ),
    ).rejects.toThrow();
    await expect(
      pool.query(
        `INSERT INTO organization_page (organization_id, theme_color, updated_by)
         VALUES ($1, 'red', $2)`,
        [created.organization.id, owner],
      ),
    ).rejects.toThrow();
  });

  it("stores the owner's own seller role and refuses someone else's", async () => {
    const owner = await newUser();
    const stranger = await newUser();
    const created = await orgs.create(
      owner,
      `দোকান-${randomInt(0, 1_000_000)}`,
      'retail',
    );
    orgIds.push(created.organization.id);
    const id = created.organization.id;
    async function sellerRole(userId: string): Promise<string> {
      const result = await pool.query<{ id: string }>(
        `INSERT INTO role (user_id, type) VALUES ($1, 'merchant') RETURNING id`,
        [userId],
      );
      return result.rows[0].id;
    }
    const ownRole = await sellerRole(owner);
    const strangerRole = await sellerRole(stranger);

    await expect(pages.update(owner, id, { shopRoleId: strangerRole })).rejects.toThrow(
      'error.org_page.not_your_seller_role',
    );
    const linked = await pages.update(owner, id, { shopRoleId: ownRole });
    expect(linked.shopRoleId).toBe(ownRole);
    const reread = await pages.page(id, owner);
    expect(reread.shopRoleId).toBe(ownRole);
  });
});
