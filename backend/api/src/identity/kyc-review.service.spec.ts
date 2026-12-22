/**
 * Manual KYC review — service-level tests with an in-memory repository.
 *
 * Proves the admin gate fails closed, reasons are required for rejection,
 * an admin cannot review their own role, and only pending roles move.
 */

import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

import { TransactionContext, UnitOfWork } from '../common/database/unit-of-work';

import {
  DecisionRecord,
  KycReviewRepository,
  LockedRole,
  PendingKyc,
} from './kyc-review.repository';
import { KycReviewService } from './kyc-review.service';

const ADMIN = '11111111-1111-4111-8111-00000000000a';
const MERCHANT_USER = '22222222-2222-4222-8222-000000000001';
const ROLE = '33333333-3333-4333-8333-000000000003';
const ADMIN_ROLE = '33333333-3333-4333-8333-00000000000a';

class FakeUow implements UnitOfWork {
  async withTransaction<T>(work: (tx: TransactionContext) => Promise<T>): Promise<T> {
    return work({ query: async () => [] });
  }
}

class FakeReviews extends KycReviewRepository {
  decisions: DecisionRecord[] = [];
  roles = new Map<string, LockedRole>([
    [ROLE, { id: ROLE, userId: MERCHANT_USER, kycStatus: 'pending' }],
    [ADMIN_ROLE, { id: ADMIN_ROLE, userId: ADMIN, kycStatus: 'pending' }],
  ]);

  override async listPending(): Promise<PendingKyc[]> {
    return [...this.roles.values()]
      .filter((role) => role.kycStatus === 'pending')
      .map((role) => ({
        roleId: role.id,
        userId: role.userId,
        roleType: 'merchant',
        businessNameBn: 'রহিম স্টোর',
        phoneE164: '+8801700000000',
        nidNumber: '1234567890',
        submissionId: 'sub-1',
        documentUrls: ['https://storage.example.com/nid.jpg'],
        submittedAt: new Date(),
      }));
  }

  override async lockRole(_tx: TransactionContext, roleId: string) {
    return this.roles.get(roleId) ?? null;
  }

  override async latestSubmissionId() {
    return 'sub-1';
  }

  override async applyDecision(_tx: TransactionContext, record: DecisionRecord) {
    this.decisions.push(record);
    const role = this.roles.get(record.roleId)!;
    this.roles.set(record.roleId, { ...role, kycStatus: record.decision });
  }
}

function config(admins: string | undefined): ConfigService {
  return { get: () => admins } as unknown as ConfigService;
}

function build(admins: string | undefined = ADMIN) {
  const reviews = new FakeReviews();
  const service = new KycReviewService(new FakeUow(), reviews, config(admins));
  return { reviews, service };
}

describe('KycReviewService', () => {
  it('hides the queue from non-admins and when no admin is configured', async () => {
    await expect(build().service.pending(MERCHANT_USER)).rejects.toBeInstanceOf(
      NotFoundException,
    );
    await expect(build(undefined).service.pending(ADMIN)).rejects.toBeInstanceOf(
      NotFoundException,
    );
    await expect(build('not-a-uuid, ,').service.pending(ADMIN)).rejects.toBeInstanceOf(
      NotFoundException,
    );
  });

  it('lists pending submissions for an admin', async () => {
    const queue = await build(` ${ADMIN.toUpperCase()} , other`).service.pending(ADMIN);
    expect(queue.map((item) => item.roleId)).toContain(ROLE);
  });

  it('approves a pending merchant and records who decided', async () => {
    const { service, reviews } = build();
    const result = await service.decide({
      reviewerUserId: ADMIN,
      roleId: ROLE,
      decision: 'verified',
    });
    expect(result).toEqual({ roleId: ROLE, status: 'verified' });
    expect(reviews.decisions).toEqual([
      {
        roleId: ROLE,
        userId: MERCHANT_USER,
        submissionId: 'sub-1',
        decision: 'verified',
        reviewerUserId: ADMIN,
        reasonKey: null,
      },
    ]);
  });

  it('requires a known reason to reject, and no reason to approve', async () => {
    const { service, reviews } = build();
    await expect(
      service.decide({ reviewerUserId: ADMIN, roleId: ROLE, decision: 'rejected' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      service.decide({
        reviewerUserId: ADMIN,
        roleId: ROLE,
        decision: 'rejected',
        reasonKey: 'free text',
      }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      service.decide({
        reviewerUserId: ADMIN,
        roleId: ROLE,
        decision: 'verified',
        reasonKey: 'kyc.reject.incomplete',
      }),
    ).rejects.toBeInstanceOf(BadRequestException);
    expect(reviews.decisions).toHaveLength(0);

    await service.decide({
      reviewerUserId: ADMIN,
      roleId: ROLE,
      decision: 'rejected',
      reasonKey: 'kyc.reject.invalid_nid',
    });
    expect(reviews.decisions[0].reasonKey).toBe('kyc.reject.invalid_nid');
  });

  it('refuses self-review, unknown roles and roles that are not pending', async () => {
    const { service } = build();
    await expect(
      service.decide({ reviewerUserId: ADMIN, roleId: ADMIN_ROLE, decision: 'verified' }),
    ).rejects.toBeInstanceOf(ForbiddenException);
    await expect(
      service.decide({
        reviewerUserId: ADMIN,
        roleId: '33333333-3333-4333-8333-0000000000ff',
        decision: 'verified',
      }),
    ).rejects.toBeInstanceOf(NotFoundException);

    await service.decide({ reviewerUserId: ADMIN, roleId: ROLE, decision: 'verified' });
    await expect(
      service.decide({ reviewerUserId: ADMIN, roleId: ROLE, decision: 'verified' }),
    ).rejects.toBeInstanceOf(ConflictException);
  });

  it('refuses decisions from non-admins', async () => {
    await expect(
      build().service.decide({
        reviewerUserId: MERCHANT_USER,
        roleId: ROLE,
        decision: 'verified',
      }),
    ).rejects.toBeInstanceOf(NotFoundException);
  });
});
