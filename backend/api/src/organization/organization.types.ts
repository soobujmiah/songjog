/** Organization and membership domain types. */

export const MEMBERSHIP_ROLES = [
  'owner',
  'admin',
  'staff',
  'teacher',
  'student',
  'guardian',
  'member',
  'patient',
  'customer',
] as const;

export type MembershipRole = (typeof MEMBERSHIP_ROLES)[number];

/** Roles a person may ask for with a join code. Owner/admin are granted only. */
export const JOINABLE_ROLES = [
  'staff',
  'teacher',
  'student',
  'guardian',
  'member',
  'patient',
  'customer',
] as const;

export type JoinableRole = (typeof JOINABLE_ROLES)[number];

export type MembershipStatus = 'pending' | 'active' | 'rejected' | 'removed';

export interface OrganizationRecord {
  readonly id: string;
  readonly name: string;
  readonly orgType: string;
  readonly ownerUserId: string;
  readonly joinCode: string;
}

export interface MembershipRecord {
  readonly id: string;
  readonly organizationId: string;
  readonly userId: string;
  readonly role: MembershipRole;
  readonly status: MembershipStatus;
  readonly requestedAt: Date;
}

/** A membership joined with its organization, for the context switcher. */
export interface MembershipContext {
  readonly membership: MembershipRecord;
  readonly organization: OrganizationRecord;
}

/** A membership joined with the member's public profile, for admins. */
export interface MemberRow {
  readonly membership: MembershipRecord;
  readonly displayName: string | null;
  readonly email: string | null;
  readonly phone: string | null;
}

export function canManage(membership: MembershipRecord | null): boolean {
  return (
    membership !== null &&
    membership.status === 'active' &&
    (membership.role === 'owner' || membership.role === 'admin')
  );
}

const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/** Eight characters without look-alikes (no 0/O, 1/I). */
export function generateJoinCode(randomByte: () => number): string {
  let code = '';
  for (let i = 0; i < 8; i += 1) {
    code += CODE_ALPHABET[randomByte() % CODE_ALPHABET.length];
  }
  return code;
}

export function normalizeJoinCode(input: string): string {
  return input.replace(/[\s-]/g, '').toUpperCase();
}
