/**
 * Seller listings and categories — INTEGRATION test against real PostgreSQL
 * (migration 009).
 *
 * Proves migration 009 gives every database the reference categories with
 * prohibited ones hidden from sellers, and that a seller sees all their own
 * listings while a visitor sees only the active ones.
 *
 * Skips itself when DATABASE_URL is absent. CI always provides one.
 */

import { randomInt } from 'node:crypto';

import { Pool } from 'pg';

import { CatalogRepository } from '../src/catalog/catalog.repository';

const DATABASE_URL = process.env.DATABASE_URL;
const describeIfDb = DATABASE_URL ? describe : describe.skip;

describeIfDb('Seller listings against real PostgreSQL', () => {
  let pool: Pool;
  let repo: CatalogRepository;
  let userId: string;
  const locations: string[] = [];

  beforeAll(async () => {
    pool = new Pool({ connectionString: DATABASE_URL });
    repo = new CatalogRepository(pool);
    const phone = `+88018${String(randomInt(0, 99_999_999)).padStart(8, '0')}`;
    const user = await pool.query<{ id: string }>(
      `INSERT INTO app_user (phone_e164) VALUES ($1) RETURNING id`,
      [phone],
    );
    userId = user.rows[0].id;
  });

  afterAll(async () => {
    if (userId) {
      await pool.query(
        `DELETE FROM listing WHERE owner_role_id IN (SELECT id FROM role WHERE user_id = $1)`,
        [userId],
      );
      await pool.query(`DELETE FROM app_user WHERE id = $1`, [userId]);
    }
    if (locations.length > 0) {
      await pool.query(`DELETE FROM location WHERE id = ANY($1::uuid[])`, [locations]);
    }
    await pool?.end();
  });

  it('lists the reference categories without the prohibited ones', async () => {
    const slugs = (await repo.listCategories()).map((row) => row.slug);
    expect(slugs).toEqual(expect.arrayContaining(['grocery', 'fashion', 'services']));
    expect(slugs).not.toContain('lottery');
    expect(slugs).not.toContain('mlm');
  });

  it('shows a seller all their listings and a visitor only active ones', async () => {
    const role = await pool.query<{ id: string }>(
      `INSERT INTO role (user_id, type) VALUES ($1, 'merchant') RETURNING id`,
      [userId],
    );
    const roleId = role.rows[0].id;
    const location = await pool.query<{ id: string }>(
      `INSERT INTO location (division, district, upazila_thana)
       VALUES ('Dhaka', 'Dhaka', 'Mirpur') RETURNING id`,
    );
    locations.push(location.rows[0].id);
    const grocery = (await repo.listCategories()).find((row) => row.slug === 'grocery')!;
    const add = (titleBn: string) =>
      repo.insertListing({
        ownerRoleId: roleId,
        locationId: location.rows[0].id,
        type: 'product',
        categoryId: grocery.id,
        titleBn,
        titleEn: null,
        descriptionBn: null,
        descriptionEn: null,
        priceBdt: '120.00',
        readyToShip: true,
        stockQty: 5,
        lat: null,
        lng: null,
      });
    await add('চাল');
    const hidden = await add('ডাল');
    await pool.query(`UPDATE listing SET is_active = FALSE WHERE id = $1`, [hidden]);

    const own = await repo.listByOwner(roleId, false, 100);
    expect(own.map((row) => row.title_bn).sort()).toEqual(['ডাল', 'চাল'].sort());
    const visible = await repo.listByOwner(roleId, true, 100);
    expect(visible.map((row) => row.title_bn)).toEqual(['চাল']);
    expect(visible[0].price_bdt).toBe('120.00');
  });
});
