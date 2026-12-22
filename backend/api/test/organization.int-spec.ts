/**
 * Organizations — INTEGRATION test against real PostgreSQL (migration 005).
 *
 * Proves the owner membership is created in the same transaction as the
 * organization, the join upsert only re-opens rejected/removed rows, the
 * context and member queries, and the schema CHECKs.
 *
 * Skips itself when DATABASE_URL is absent. CI always provides one.
 */

import { randomInt } from 'node:crypto';

import { Pool } from 'pg';

import { PgUnitOfWork } from '../src/common/database/pg-unit-of-work';
import { RateLimitDecision, RateLimiter } from '../src/common/rate-limit/rate-limiter';
import { OrganizationRepository } from '../src/organization/organization.repository';
import { OrganizationService } from '../src/organization/organization.service';

const DATABASE_URL = process.env.DATABASE_URL;
const describeIfDb = DATABASE_URL ? describe : describe.skip;

class AllowAll implements RateLimiter {
  async hit(): Promise<RateLimitDecision> {
    return { allowed: true, remaining: 99, resetSeconds: 0 };
  }
}

describeIfDb('Organizations against real PostgreSQL', () => {
  let pool: Pool;
  let service: OrganizationService;
  const users: string[] = [];
  const orgs: string[] = [];

  async function newUser(): Promise<string> {
    const phone = `+88018${String(randomInt(0, 99_999_999)).padStart(8, '0')}`;
    const result = await pool.query<{ id: string }>(
      `INSERT INTO app_user (phone_e164, display_name) VALUES ($1, 'পরীক্ষা') RETURNING id`,
      [phone],
    );
    users.push(result.rows[0].id);
    return result.rows[0].id;
  }

  beforeAll(async () => {
    pool = new Pool({ connectionString: DATABASE_URL });
    const repository = new OrganizationRepository(pool, new PgUnitOfWork(pool));
    service = new OrganizationService(repository, new AllowAll());
  });

  afterAll(async () => {
    if (orgs.length > 0) {
      await pool.query(`DELETE FROM membership WHERE organization_id = ANY($1::uuid[])`, [
        orgs,
      ]);
      await pool.query(`DELETE FROM organization WHERE id = ANY($1::uuid[])`, [orgs]);
    }
    if (users.length > 0) {
      await pool.query(`DELETE FROM app_user WHERE id = ANY($1::uuid[])`, [users]);
    }
    await pool?.end();
  });

  it('runs create, join, approve, remove and re-join', async () => {
    const owner = await newUser();
    const student = await newUser();

    const created = await service.create(
      owner,
      'কমিউনিটি প্যারামেডিক ইনস্টিটিউট',
      'medicalInstitute',
    );
    orgs.push(created.organization.id);
    expect(created.role).toBe('owner');
    expect(created.status).toBe('active');
    const code = created.organization.joinCode!;

    const joined = await service.join(student, code.toLowerCase(), 'student');
    expect(joined.status).toBe('requested');
    expect((await service.join(student, code, 'teacher')).status).toBe('already_member');

    const pending = await service.members(owner, created.organization.id, 'pending');
    expect(pending).toHaveLength(1);
    expect(pending[0].role).toBe('student');
    expect(pending[0].displayName).toBe('পরীক্ষা');

    await service.decide(owner, created.organization.id, pending[0].membershipId, 'approve');
    const contexts = await service.contexts(student);
    expect(contexts).toHaveLength(1);
    expect(contexts[0].status).toBe('active');
    expect(contexts[0].organization.joinCode).toBeNull();

    await service.decide(owner, created.organization.id, pending[0].membershipId, 'remove');
    expect(await service.contexts(student)).toEqual([]);
    expect((await service.join(student, code, 'guardian')).status).toBe('requested');
    const [again] = await service.members(owner, created.organization.id, 'pending');
    expect(again.membershipId).toBe(pending[0].membershipId);
    expect(again.role).toBe('guardian');

    const rotated = await service.rotateJoinCode(owner, created.organization.id);
    expect(rotated.joinCode).not.toBe(code);
    expect((await service.join(student, code, 'student')).status).toBe('not_found');
  });

  it('enforces one membership per person and recorded decisions', async () => {
    const owner = await newUser();
    const created = await service.create(owner, 'আলোর পাঠশালা', 'school');
    orgs.push(created.organization.id);

    await expect(
      pool.query(
        `INSERT INTO membership (organization_id, user_id, role, status)
         VALUES ($1, $2, 'student', 'pending')`,
        [created.organization.id, owner],
      ),
    ).rejects.toThrow(/membership_unique/);

    const other = await newUser();
    await expect(
      pool.query(
        `INSERT INTO membership (organization_id, user_id, role, status)
         VALUES ($1, $2, 'student', 'active')`,
        [created.organization.id, other],
      ),
    ).rejects.toThrow(/membership_decision_recorded/);

    await expect(
      pool.query(`UPDATE organization SET join_code = 'abc' WHERE id = $1`, [
        created.organization.id,
      ]),
    ).rejects.toThrow(/check constraint/);
  });
});
