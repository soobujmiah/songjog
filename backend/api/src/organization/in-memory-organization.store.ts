/**
 * In-memory OrganizationStore for unit tests. Mirrors the PostgreSQL rules
 * that matter to the service: one membership per (organization, user), an
 * active owner membership created with the organization, and re-opening
 * only rejected or removed requests.
 */

import { OrganizationStore } from './organization.store';
import {
  JoinableRole,
  MemberRow,
  MembershipContext,
  MembershipRecord,
  MembershipStatus,
  OrganizationRecord,
} from './organization.types';

interface Profile {
  readonly displayName: string | null;
  readonly email: string | null;
}

export class InMemoryOrganizationStore implements OrganizationStore {
  private orgs = new Map<string, OrganizationRecord>();
  private memberships = new Map<string, MembershipRecord>();
  private profiles = new Map<string, Profile>();
  private seq = 0;

  private id(prefix: string): string {
    this.seq += 1;
    return `${prefix}-${this.seq}`;
  }

  /** Test helper: every organization, for page search. */
  allOrganizations(): OrganizationRecord[] {
    return [...this.orgs.values()];
  }

  /** Test helper: the public profile returned to managers. */
  setProfile(userId: string, displayName: string | null, email: string | null): void {
    this.profiles.set(userId, { displayName, email });
  }

  async createWithOwner(
    ownerUserId: string,
    name: string,
    orgType: string,
    joinCode: string,
  ): Promise<OrganizationRecord> {
    if (await this.findByJoinCode(joinCode)) throw new Error('duplicate join code');
    const org = { id: this.id('org'), name, orgType, ownerUserId, joinCode };
    this.orgs.set(org.id, org);
    const membership: MembershipRecord = {
      id: this.id('mem'),
      organizationId: org.id,
      userId: ownerUserId,
      role: 'owner',
      status: 'active',
      requestedAt: new Date(),
    };
    this.memberships.set(membership.id, membership);
    return org;
  }

  async findById(organizationId: string): Promise<OrganizationRecord | null> {
    return this.orgs.get(organizationId) ?? null;
  }

  async findByJoinCode(joinCode: string): Promise<OrganizationRecord | null> {
    return [...this.orgs.values()].find((org) => org.joinCode === joinCode) ?? null;
  }

  async setJoinCode(
    organizationId: string,
    joinCode: string,
  ): Promise<OrganizationRecord> {
    const org = { ...this.orgs.get(organizationId)!, joinCode };
    this.orgs.set(organizationId, org);
    return org;
  }

  async membershipOf(
    organizationId: string,
    userId: string,
  ): Promise<MembershipRecord | null> {
    return (
      [...this.memberships.values()].find(
        (m) => m.organizationId === organizationId && m.userId === userId,
      ) ?? null
    );
  }

  async membershipById(membershipId: string): Promise<MembershipRecord | null> {
    return this.memberships.get(membershipId) ?? null;
  }

  async requestMembership(
    organizationId: string,
    userId: string,
    role: JoinableRole,
  ): Promise<MembershipRecord> {
    const existing = await this.membershipOf(organizationId, userId);
    if (existing && existing.status !== 'rejected' && existing.status !== 'removed') {
      return existing;
    }
    const membership: MembershipRecord = {
      id: existing?.id ?? this.id('mem'),
      organizationId,
      userId,
      role,
      status: 'pending',
      requestedAt: new Date(),
    };
    this.memberships.set(membership.id, membership);
    return membership;
  }

  async decide(
    membershipId: string,
    status: Extract<MembershipStatus, 'active' | 'rejected' | 'removed'>,
  ): Promise<MembershipRecord> {
    const membership = { ...this.memberships.get(membershipId)!, status };
    this.memberships.set(membershipId, membership);
    return membership;
  }

  async contextsFor(userId: string): Promise<MembershipContext[]> {
    return [...this.memberships.values()]
      .filter((m) => m.userId === userId)
      .map((membership) => ({
        membership,
        organization: this.orgs.get(membership.organizationId)!,
      }));
  }

  async members(organizationId: string, status?: MembershipStatus): Promise<MemberRow[]> {
    return [...this.memberships.values()]
      .filter((m) => m.organizationId === organizationId)
      .filter((m) => !status || m.status === status)
      .map((membership) => ({
        membership,
        displayName: this.profiles.get(membership.userId)?.displayName ?? null,
        email: this.profiles.get(membership.userId)?.email ?? null,
        phone: null,
      }));
  }
}
