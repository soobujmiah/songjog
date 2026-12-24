/**
 * Organizations and memberships: one account, many roles.
 *
 * Every decision is made from the verified session's user id and
 * membership rows loaded here. A join code only creates a pending request;
 * an active owner/admin must approve it.
 */

import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { randomInt } from 'node:crypto';

import {
  RATE_LIMITER,
  RATE_LIMITS,
  RateLimiter,
} from '../common/rate-limit/rate-limiter';

import { ORGANIZATION_STORE, OrganizationStore } from './organization.store';
import {
  canManage,
  generateJoinCode,
  JoinableRole,
  MemberRow,
  MembershipRecord,
  MembershipStatus,
  normalizeJoinCode,
  OrganizationRecord,
} from './organization.types';

export interface OrganizationView {
  readonly id: string;
  readonly name: string;
  readonly orgType: string;
  /** Shown to owners and admins only. */
  readonly joinCode: string | null;
}

export interface ContextView {
  readonly membershipId: string;
  readonly role: MembershipRecord['role'];
  readonly status: MembershipStatus;
  readonly organization: OrganizationView;
}

export interface MemberView {
  readonly membershipId: string;
  readonly userId: string;
  readonly role: MembershipRecord['role'];
  readonly status: MembershipStatus;
  readonly displayName: string | null;
  readonly email: string | null;
  readonly phone: string | null;
  readonly requestedAt: string;
}

export type JoinResult =
  | { readonly status: 'requested' | 'already_member'; readonly context: ContextView }
  | { readonly status: 'not_found' }
  | { readonly status: 'rate_limited'; readonly retryAfterSeconds: number };

const randomByte = () => randomInt(0, 256);

function view(org: OrganizationRecord, revealCode: boolean): OrganizationView {
  return {
    id: org.id,
    name: org.name,
    orgType: org.orgType,
    joinCode: revealCode ? org.joinCode : null,
  };
}

function contextView(membership: MembershipRecord, org: OrganizationRecord): ContextView {
  return {
    membershipId: membership.id,
    role: membership.role,
    status: membership.status,
    organization: view(org, canManage(membership)),
  };
}

function memberView(row: MemberRow): MemberView {
  return {
    membershipId: row.membership.id,
    userId: row.membership.userId,
    role: row.membership.role,
    status: row.membership.status,
    displayName: row.displayName,
    email: row.email,
    phone: row.phone,
    requestedAt: row.membership.requestedAt.toISOString(),
  };
}

@Injectable()
export class OrganizationService {
  constructor(
    @Inject(ORGANIZATION_STORE) private readonly store: OrganizationStore,
    @Inject(RATE_LIMITER) private readonly rateLimiter: RateLimiter,
  ) {}

  async create(userId: string, name: string, orgType: string): Promise<ContextView> {
    const trimmed = name.trim();
    if (trimmed.length === 0) throw new BadRequestException('error.org.name_required');
    // Retry on the rare join-code collision (UNIQUE constraint).
    for (let attempt = 0; attempt < 5; attempt += 1) {
      const code = generateJoinCode(randomByte);
      if (await this.store.findByJoinCode(code)) continue;
      const org = await this.store.createWithOwner(userId, trimmed, orgType, code);
      const membership = await this.store.membershipOf(org.id, userId);
      return contextView(membership!, org);
    }
    throw new ConflictException('error.org.join_code_unavailable');
  }

  async contexts(userId: string): Promise<ContextView[]> {
    const rows = await this.store.contextsFor(userId);
    return rows
      .filter((row) => row.membership.status !== 'removed')
      .map((row) => contextView(row.membership, row.organization));
  }

  async join(userId: string, rawCode: string, role: JoinableRole): Promise<JoinResult> {
    const policy = RATE_LIMITS.orgJoin;
    const decision = await this.rateLimiter.hit(
      `org:join:${userId}`,
      policy.limit,
      policy.windowSeconds,
    );
    if (!decision.allowed) {
      return { status: 'rate_limited', retryAfterSeconds: decision.resetSeconds };
    }
    const org = await this.store.findByJoinCode(normalizeJoinCode(rawCode));
    if (!org) return { status: 'not_found' };
    const existing = await this.store.membershipOf(org.id, userId);
    if (existing && (existing.status === 'active' || existing.status === 'pending')) {
      return { status: 'already_member', context: contextView(existing, org) };
    }
    const membership = await this.store.requestMembership(org.id, userId, role);
    return { status: 'requested', context: contextView(membership, org) };
  }

  async members(
    userId: string,
    organizationId: string,
    status?: MembershipStatus,
  ): Promise<MemberView[]> {
    await this.requireManager(userId, organizationId);
    return (await this.store.members(organizationId, status)).map(memberView);
  }

  async decide(
    userId: string,
    organizationId: string,
    membershipId: string,
    decision: 'approve' | 'reject' | 'remove',
  ): Promise<MemberView[]> {
    await this.requireManager(userId, organizationId);
    const target = await this.store.membershipById(membershipId);
    if (!target || target.organizationId !== organizationId) {
      throw new NotFoundException('error.org.membership_not_found');
    }
    if (target.role === 'owner') {
      // Ownership transfer needs its own reviewed flow; never by approval.
      throw new ForbiddenException('error.org.owner_cannot_be_changed');
    }
    if (decision !== 'remove' && target.status !== 'pending') {
      throw new ConflictException('error.org.not_pending');
    }
    const next = { approve: 'active', reject: 'rejected', remove: 'removed' } as const;
    await this.store.decide(membershipId, next[decision], userId);
    return this.members(userId, organizationId);
  }

  async rotateJoinCode(
    userId: string,
    organizationId: string,
  ): Promise<OrganizationView> {
    await this.requireManager(userId, organizationId);
    for (let attempt = 0; attempt < 5; attempt += 1) {
      const code = generateJoinCode(randomByte);
      if (await this.store.findByJoinCode(code)) continue;
      return view(await this.store.setJoinCode(organizationId, code), true);
    }
    throw new ConflictException('error.org.join_code_unavailable');
  }

  private async requireManager(userId: string, organizationId: string): Promise<void> {
    const org = await this.store.findById(organizationId);
    const membership = org ? await this.store.membershipOf(organizationId, userId) : null;
    if (!org || !canManage(membership)) {
      // Same answer for "no such organization" and "not allowed".
      throw new NotFoundException('error.org.not_found');
    }
  }
}
