/**
 * Manual KYC review — INTEGRATION test against real PostgreSQL
 * (migrations 002 and 006).
 *
 * Proves a decision updates role and person status and appends an audit
 * row tied to the submission, in one transaction, and that the schema
 * refuses a rejection without a reason.
 *
 * Skips itself when DATABASE_URL is absent. CI always provides one.
 */

import { randomInt } from 'node:crypto';

import { ConfigService } from '@nestjs/config';
import { Pool } from 'pg';

import { PgUnitOfWork } from '../src/common/database/pg-unit-of-work';
import { KycReviewRepository } from '../src/identity/kyc-review.repository';
import { KycReviewService } from '../src/identity/kyc-review.service';
import { UserRepository } from '../src/identity/user.repository';

const DATABASE_URL = process.env.DATABASE_URL;
const describeIfDb = DATABASE_URL ? describe : describe.skip;

describeIfDb('KYC review against real PostgreSQL', () => {
  let pool: Pool;
  let uow: PgUnitOfWork;
  const users: string[] = [];

  async function newUser(): Promise<string> {
    const phone = `+88017${String(randomInt(0, 99_999_999)).padStart(8, '0')}`;
    const result = await pool.query<{ id: string }>(
      `INSERT INTO app_user (phone_e164, display_name)
       VALUES ($1, 'পরীক্ষা') RETURNING id`,
      [phone],
    );
    users.push(result.rows[0].id);
    return result.rows[0].id;
  }

  async function pendingMerchant(): Promise<{ userId: string; roleId: string }> {
    const userId = await newUser();
    const role = await pool.query<{ id: string }>(
      `INSERT INTO role (user_id, type, profile)
       VALUES ($1, 'merchant', '{"businessNameBn":"রহিম স্টোর"}'::jsonb) RETURNING id`,
      [userId],
    );
    const roleId = role.rows[0].id;
    await uow.withTransaction((tx) =>
      new UserRepository().submitKyc(tx, userId, roleId, '1234567890', [
        'https://storage.example.com/nid.jpg',
      ]),
    );
    return { userId, roleId };
  }

  function serviceFor(admin: string): KycReviewService {
    const config = { get: () => admin } as unknown as ConfigService;
    return new KycReviewService(uow, new KycReviewRepository(), config);
  }

  beforeAll(() => {
    pool = new Pool({ connectionString: DATABASE_URL });
    uow = new PgUnitOfWork(pool);
  });

  afterAll(async () => {
    if (users.length > 0) {
      await pool.query(
        `DELETE FROM kyc_decision WHERE reviewer_user_id = ANY($1::uuid[])`,
        [users],
      );
      await pool.query(`DELETE FROM app_user WHERE id = ANY($1::uuid[])`, [users]);
    }
    await pool?.end();
  });

  it('approves a pending merchant and keeps the audit trail', async () => {
    const admin = await newUser();
    const { userId, roleId } = await pendingMerchant();
    const service = serviceFor(admin);

    const queue = await service.pending(admin);
    const item = queue.find((entry) => entry.roleId === roleId);
    expect(item?.businessNameBn).toBe('রহিম স্টোর');
    expect(item?.documentUrls).toEqual(['https://storage.example.com/nid.jpg']);

    await service.decide({ reviewerUserId: admin, roleId, decision: 'verified' });

    const role = await pool.query(
      `SELECT kyc_status::text AS s FROM role WHERE id = $1`,
      [roleId],
    );
    expect(role.rows[0].s).toBe('verified');
    const person = await pool.query(
      `SELECT nid_verification_status::text AS s FROM app_user WHERE id = $1`,
      [userId],
    );
    expect(person.rows[0].s).toBe('verified');
    const audit = await pool.query(
      `SELECT d.decision::text AS decision, d.reviewer_user_id, d.submission_id
         FROM kyc_decision d WHERE d.role_id = $1`,
      [roleId],
    );
    expect(audit.rows).toHaveLength(1);
    expect(audit.rows[0].decision).toBe('verified');
    expect(audit.rows[0].reviewer_user_id).toBe(admin);
    expect(audit.rows[0].submission_id).not.toBeNull();

    expect((await service.pending(admin)).some((entry) => entry.roleId === roleId)).toBe(
      false,
    );
  });

  it('rejects with a reason, and the schema refuses one without', async () => {
    const admin = await newUser();
    const { roleId } = await pendingMerchant();

    await serviceFor(admin).decide({
      reviewerUserId: admin,
      roleId,
      decision: 'rejected',
      reasonKey: 'kyc.reject.unreadable_document',
    });
    const role = await pool.query(
      `SELECT kyc_status::text AS s FROM role WHERE id = $1`,
      [roleId],
    );
    expect(role.rows[0].s).toBe('rejected');

    await expect(
      pool.query(
        `INSERT INTO kyc_decision (role_id, decision, reviewer_user_id)
         VALUES ($1, 'rejected', $2)`,
        [roleId, admin],
      ),
    ).rejects.toThrow();
  });
});
