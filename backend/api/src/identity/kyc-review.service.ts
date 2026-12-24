/**
 * Manual KYC review by platform admins (compliance row K1).
 *
 * The owner chose manual review: an admin reads a merchant's NID submission
 * and approves or rejects it. Only approval moves role.kyc_status to
 * 'verified', which is what lets CatalogService and OrderService accept the
 * merchant.
 *
 * Who is an admin comes from PLATFORM_ADMIN_USER_IDS in deployment config
 * (see common/auth/platform-admins.ts). Non-admins get the same 404 as an
 * unknown route would, so the review surface is not advertised.
 */

import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

import { isPlatformAdmin, parsePlatformAdmins } from '../common/auth/platform-admins';
import { UNIT_OF_WORK, UnitOfWork } from '../common/database/unit-of-work';

import { KycDecision, KycReviewRepository, PendingKyc } from './kyc-review.repository';

/** Rejection reasons the merchant sees, as i18n keys. */
export const KYC_REJECT_REASONS = [
  'kyc.reject.unreadable_document',
  'kyc.reject.details_mismatch',
  'kyc.reject.invalid_nid',
  'kyc.reject.incomplete',
] as const;

export type KycRejectReason = (typeof KYC_REJECT_REASONS)[number];

export interface DecideKycCommand {
  readonly reviewerUserId: string;
  readonly roleId: string;
  readonly decision: KycDecision;
  readonly reasonKey?: string | null;
}

export interface DecidedKyc {
  readonly roleId: string;
  readonly status: KycDecision;
}

const QUEUE_LIMIT = 100;

@Injectable()
export class KycReviewService {
  constructor(
    @Inject(UNIT_OF_WORK) private readonly uow: UnitOfWork,
    private readonly reviews: KycReviewRepository,
    private readonly config: ConfigService,
  ) {}

  async pending(callerUserId: string): Promise<PendingKyc[]> {
    this.assertAdmin(callerUserId);
    return this.uow.withTransaction((tx) => this.reviews.listPending(tx, QUEUE_LIMIT));
  }

  async decide(command: DecideKycCommand): Promise<DecidedKyc> {
    this.assertAdmin(command.reviewerUserId);

    const reasonKey = command.reasonKey ?? null;
    if (command.decision === 'rejected') {
      if (!reasonKey || !(KYC_REJECT_REASONS as readonly string[]).includes(reasonKey)) {
        throw new BadRequestException('error.kyc_review.reason_required');
      }
    } else if (reasonKey !== null) {
      throw new BadRequestException('error.kyc_review.reason_only_for_reject');
    }

    await this.uow.withTransaction(async (tx) => {
      const role = await this.reviews.lockRole(tx, command.roleId);
      if (!role) {
        throw new NotFoundException('error.kyc_review.role_not_found');
      }
      if (role.userId === command.reviewerUserId) {
        // Separation of duties: an admin never approves their own shop.
        throw new ForbiddenException('error.kyc_review.own_role');
      }
      if (role.kycStatus !== 'pending') {
        throw new ConflictException('error.kyc_review.not_pending');
      }

      await this.reviews.applyDecision(tx, {
        roleId: role.id,
        userId: role.userId,
        submissionId: await this.reviews.latestSubmissionId(tx, role.id),
        decision: command.decision,
        reviewerUserId: command.reviewerUserId,
        reasonKey,
      });
    });

    return { roleId: command.roleId, status: command.decision };
  }

  private assertAdmin(userId: string): void {
    const raw = this.config.get<string>('PLATFORM_ADMIN_USER_IDS');
    const admins = parsePlatformAdmins(raw);
    if (!isPlatformAdmin(admins, userId)) {
      throw new NotFoundException('error.not_found');
    }
  }
}
