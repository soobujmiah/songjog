/** Organization persistence boundary (PostgreSQL in production, memory in tests). */

import {
  JoinableRole,
  MemberRow,
  MembershipContext,
  MembershipRecord,
  MembershipStatus,
  OrganizationRecord,
} from './organization.types';

export const ORGANIZATION_STORE = Symbol('ORGANIZATION_STORE');

export interface OrganizationStore {
  /** Creates the organization and its active owner membership together. */
  createWithOwner(
    ownerUserId: string,
    name: string,
    orgType: string,
    joinCode: string,
  ): Promise<OrganizationRecord>;
  findById(organizationId: string): Promise<OrganizationRecord | null>;
  findByJoinCode(joinCode: string): Promise<OrganizationRecord | null>;
  setJoinCode(organizationId: string, joinCode: string): Promise<OrganizationRecord>;
  membershipOf(organizationId: string, userId: string): Promise<MembershipRecord | null>;
  membershipById(membershipId: string): Promise<MembershipRecord | null>;
  /** Creates a pending request, or re-opens a rejected/removed one. */
  requestMembership(
    organizationId: string,
    userId: string,
    role: JoinableRole,
  ): Promise<MembershipRecord>;
  decide(
    membershipId: string,
    status: Extract<MembershipStatus, 'active' | 'rejected' | 'removed'>,
    decidedBy: string,
  ): Promise<MembershipRecord>;
  contextsFor(userId: string): Promise<MembershipContext[]>;
  members(organizationId: string, status?: MembershipStatus): Promise<MemberRow[]>;
}
