/**
 * Organization repository (PostgreSQL). Owns `organization` and `membership`
 * (migration 005). All parameters are bound.
 */

import { Inject, Injectable } from '@nestjs/common';
import { Pool } from 'pg';

import { PG_POOL } from '../common/database/pg.provider';
import { UNIT_OF_WORK, UnitOfWork } from '../common/database/unit-of-work';

import { OrganizationStore } from './organization.store';
import {
  JoinableRole,
  MemberRow,
  MembershipContext,
  MembershipRecord,
  MembershipRole,
  MembershipStatus,
  OrganizationRecord,
} from './organization.types';

interface OrganizationRow {
  id: string;
  name: string;
  org_type: string;
  owner_user_id: string;
  join_code: string;
}

interface MembershipRow {
  id: string;
  organization_id: string;
  user_id: string;
  role: MembershipRole;
  status: MembershipStatus;
  requested_at: Date;
}

const ORG_COLUMNS = 'o.id, o.name, o.org_type, o.owner_user_id, o.join_code';
const MEMBERSHIP_COLUMNS =
  'm.id, m.organization_id, m.user_id, m.role, m.status, m.requested_at';

function toOrganization(row: OrganizationRow): OrganizationRecord {
  return {
    id: row.id,
    name: row.name,
    orgType: row.org_type,
    ownerUserId: row.owner_user_id,
    joinCode: row.join_code,
  };
}

function toMembership(row: MembershipRow): MembershipRecord {
  return {
    id: row.id,
    organizationId: row.organization_id,
    userId: row.user_id,
    role: row.role,
    status: row.status,
    requestedAt: row.requested_at,
  };
}

@Injectable()
export class OrganizationRepository implements OrganizationStore {
  constructor(
    @Inject(PG_POOL) private readonly pool: Pool,
    @Inject(UNIT_OF_WORK) private readonly uow: UnitOfWork,
  ) {}

  createWithOwner(
    ownerUserId: string,
    name: string,
    orgType: string,
    joinCode: string,
  ): Promise<OrganizationRecord> {
    return this.uow.withTransaction(async (tx) => {
      const orgs = await tx.query<OrganizationRow>(
        `INSERT INTO organization AS o (name, org_type, owner_user_id, join_code)
         VALUES ($1, $2, $3, $4)
         RETURNING ${ORG_COLUMNS}`,
        [name, orgType, ownerUserId, joinCode],
      );
      const org = orgs[0];
      await tx.query(
        `INSERT INTO membership
           (organization_id, user_id, role, status, decided_at, decided_by)
         VALUES ($1, $2, 'owner', 'active', now(), $2)`,
        [org.id, ownerUserId],
      );
      return toOrganization(org);
    });
  }

  async findById(organizationId: string): Promise<OrganizationRecord | null> {
    const result = await this.pool.query<OrganizationRow>(
      `SELECT ${ORG_COLUMNS} FROM organization o WHERE o.id = $1`,
      [organizationId],
    );
    return result.rows[0] ? toOrganization(result.rows[0]) : null;
  }

  async findByJoinCode(joinCode: string): Promise<OrganizationRecord | null> {
    const result = await this.pool.query<OrganizationRow>(
      `SELECT ${ORG_COLUMNS} FROM organization o WHERE o.join_code = $1`,
      [joinCode],
    );
    return result.rows[0] ? toOrganization(result.rows[0]) : null;
  }

  async setJoinCode(
    organizationId: string,
    joinCode: string,
  ): Promise<OrganizationRecord> {
    const result = await this.pool.query<OrganizationRow>(
      `UPDATE organization o SET join_code = $2, updated_at = now()
        WHERE o.id = $1
        RETURNING ${ORG_COLUMNS}`,
      [organizationId, joinCode],
    );
    return toOrganization(result.rows[0]);
  }

  async membershipOf(
    organizationId: string,
    userId: string,
  ): Promise<MembershipRecord | null> {
    const result = await this.pool.query<MembershipRow>(
      `SELECT ${MEMBERSHIP_COLUMNS} FROM membership m
        WHERE m.organization_id = $1 AND m.user_id = $2`,
      [organizationId, userId],
    );
    return result.rows[0] ? toMembership(result.rows[0]) : null;
  }

  async membershipById(membershipId: string): Promise<MembershipRecord | null> {
    const result = await this.pool.query<MembershipRow>(
      `SELECT ${MEMBERSHIP_COLUMNS} FROM membership m WHERE m.id = $1`,
      [membershipId],
    );
    return result.rows[0] ? toMembership(result.rows[0]) : null;
  }

  requestMembership(
    organizationId: string,
    userId: string,
    role: JoinableRole,
  ): Promise<MembershipRecord> {
    return this.uow.withTransaction(async (tx) => {
      // Re-opens only a rejected or removed row; an active or pending row
      // is left exactly as it is and returned unchanged.
      await tx.query(
        `INSERT INTO membership AS m (organization_id, user_id, role, status)
         VALUES ($1, $2, $3, 'pending')
         ON CONFLICT (organization_id, user_id) DO UPDATE
           SET status = 'pending', role = EXCLUDED.role, requested_at = now(),
               decided_at = NULL, decided_by = NULL
         WHERE m.status IN ('rejected', 'removed')`,
        [organizationId, userId, role],
      );
      const rows = await tx.query<MembershipRow>(
        `SELECT ${MEMBERSHIP_COLUMNS} FROM membership m
          WHERE m.organization_id = $1 AND m.user_id = $2`,
        [organizationId, userId],
      );
      return toMembership(rows[0]);
    });
  }

  async decide(
    membershipId: string,
    status: Extract<MembershipStatus, 'active' | 'rejected' | 'removed'>,
    decidedBy: string,
  ): Promise<MembershipRecord> {
    const result = await this.pool.query<MembershipRow>(
      `UPDATE membership m SET status = $2, decided_at = now(), decided_by = $3
        WHERE m.id = $1
        RETURNING ${MEMBERSHIP_COLUMNS}`,
      [membershipId, status, decidedBy],
    );
    return toMembership(result.rows[0]);
  }

  async contextsFor(userId: string): Promise<MembershipContext[]> {
    const result = await this.pool.query<MembershipRow & { org: OrganizationRow }>(
      `SELECT ${MEMBERSHIP_COLUMNS},
              json_build_object('id', o.id, 'name', o.name, 'org_type', o.org_type,
                'owner_user_id', o.owner_user_id, 'join_code', o.join_code) AS org
         FROM membership m JOIN organization o ON o.id = m.organization_id
        WHERE m.user_id = $1
        ORDER BY o.name, o.id`,
      [userId],
    );
    return result.rows.map((row) => ({
      membership: toMembership(row),
      organization: toOrganization(row.org),
    }));
  }

  async members(organizationId: string, status?: MembershipStatus): Promise<MemberRow[]> {
    const params: unknown[] = [organizationId];
    let filter = '';
    if (status) {
      params.push(status);
      filter = 'AND m.status = $2';
    }
    const result = await this.pool.query<
      MembershipRow & {
        display_name: string | null;
        email: string | null;
        phone_e164: string | null;
      }
    >(
      `SELECT ${MEMBERSHIP_COLUMNS}, u.display_name, u.email, u.phone_e164
         FROM membership m JOIN app_user u ON u.id = m.user_id
        WHERE m.organization_id = $1 ${filter}
        ORDER BY (m.status = 'pending') DESC, m.requested_at, m.id`,
      params,
    );
    return result.rows.map((row) => ({
      membership: toMembership(row),
      displayName: row.display_name,
      email: row.email,
      phone: row.phone_e164,
    }));
  }
}
