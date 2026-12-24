/**
 * KYC review persistence (migration 006).
 *
 * Every method takes a TransactionContext so a decision's three writes
 * (role, person, audit row) can never land half-done.
 */

import { Injectable } from '@nestjs/common';

import { TransactionContext } from '../common/database/unit-of-work';

export type KycDecision = 'verified' | 'rejected';

export interface PendingKyc {
  readonly roleId: string;
  readonly userId: string;
  readonly roleType: string;
  readonly businessNameBn: string | null;
  readonly phoneE164: string;
  readonly nidNumber: string | null;
  readonly submissionId: string | null;
  readonly documentUrls: readonly string[];
  readonly submittedAt: Date | null;
}

export interface LockedRole {
  readonly id: string;
  readonly userId: string;
  readonly kycStatus: string;
}

export interface DecisionRecord {
  readonly roleId: string;
  readonly userId: string;
  readonly submissionId: string | null;
  readonly decision: KycDecision;
  readonly reviewerUserId: string;
  readonly reasonKey: string | null;
}

interface PendingRow {
  role_id: string;
  user_id: string;
  role_type: string;
  business_name_bn: string | null;
  phone_e164: string;
  nid_number: string | null;
  submission_id: string | null;
  document_urls: string[] | null;
  submitted_at: Date | null;
}

@Injectable()
export class KycReviewRepository {
  /** Pending roles with their latest submission, oldest first. */
  async listPending(tx: TransactionContext, limit: number): Promise<PendingKyc[]> {
    const rows = await tx.query<PendingRow>(
      `SELECT r.id AS role_id, r.user_id, r.type::text AS role_type,
              r.profile->>'businessNameBn' AS business_name_bn,
              u.phone_e164, u.nid_number,
              s.id AS submission_id, s.document_urls, s.submitted_at
         FROM role r
         JOIN app_user u ON u.id = r.user_id
         LEFT JOIN LATERAL (
           SELECT id, document_urls, submitted_at
             FROM kyc_submission
            WHERE role_id = r.id
            ORDER BY submitted_at DESC
            LIMIT 1
         ) s ON TRUE
        WHERE r.kyc_status = 'pending' AND r.is_active
        ORDER BY s.submitted_at ASC NULLS LAST, r.created_at ASC
        LIMIT $1`,
      [limit],
    );
    return rows.map((row) => ({
      roleId: row.role_id,
      userId: row.user_id,
      roleType: row.role_type,
      businessNameBn: row.business_name_bn,
      phoneE164: row.phone_e164,
      nidNumber: row.nid_number,
      submissionId: row.submission_id,
      documentUrls: row.document_urls ?? [],
      submittedAt: row.submitted_at,
    }));
  }

  /** Locks the role row so two reviewers cannot decide it at once. */
  async lockRole(tx: TransactionContext, roleId: string): Promise<LockedRole | null> {
    const rows = await tx.query<{ id: string; user_id: string; kyc_status: string }>(
      `SELECT id, user_id, kyc_status::text AS kyc_status
         FROM role WHERE id = $1 FOR UPDATE`,
      [roleId],
    );
    const row = rows[0];
    return row ? { id: row.id, userId: row.user_id, kycStatus: row.kyc_status } : null;
  }

  async latestSubmissionId(
    tx: TransactionContext,
    roleId: string,
  ): Promise<string | null> {
    const rows = await tx.query<{ id: string }>(
      `SELECT id FROM kyc_submission WHERE role_id = $1
        ORDER BY submitted_at DESC LIMIT 1`,
      [roleId],
    );
    return rows[0]?.id ?? null;
  }

  async applyDecision(tx: TransactionContext, record: DecisionRecord): Promise<void> {
    await tx.query(`UPDATE role SET kyc_status = $2 WHERE id = $1`, [
      record.roleId,
      record.decision,
    ]);
    await tx.query(
      `UPDATE app_user SET nid_verification_status = $2, updated_at = now()
        WHERE id = $1`,
      [record.userId, record.decision],
    );
    await tx.query(
      `INSERT INTO kyc_decision
         (role_id, submission_id, decision, reviewer_user_id, reason_key)
       VALUES ($1, $2, $3, $4, $5)`,
      [
        record.roleId,
        record.submissionId,
        record.decision,
        record.reviewerUserId,
        record.reasonKey,
      ],
    );
  }
}
