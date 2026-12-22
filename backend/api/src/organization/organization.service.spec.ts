/**
 * Organization service tests (no database): one account in many
 * organizations, join requests that grant nothing until approved, and
 * managers-only member administration.
 */

import { ConflictException, ForbiddenException, NotFoundException } from '@nestjs/common';

import { RateLimitDecision, RateLimiter } from '../common/rate-limit/rate-limiter';

import { InMemoryOrganizationStore } from './in-memory-organization.store';
import { OrganizationService } from './organization.service';
import { generateJoinCode, normalizeJoinCode } from './organization.types';

const OWNER = 'user-owner';
const STUDENT = 'user-student';
const STRANGER = 'user-stranger';

class FakeLimiter implements RateLimiter {
  constructor(public allow = true) {}
  async hit(): Promise<RateLimitDecision> {
    return { allowed: this.allow, remaining: 0, resetSeconds: 600 };
  }
}

describe('organization types', () => {
  it('generates eight-character codes without look-alike characters', () => {
    let n = 0;
    const code = generateJoinCode(() => n++);
    expect(code).toMatch(/^[A-Z2-9]{8}$/);
    expect(code).not.toMatch(/[01IO]/);
  });

  it('normalizes typed codes', () => {
    expect(normalizeJoinCode(' abcd-efgh ')).toBe('ABCDEFGH');
  });
});

describe('OrganizationService', () => {
  let store: InMemoryOrganizationStore;
  let limiter: FakeLimiter;
  let service: OrganizationService;

  beforeEach(() => {
    store = new InMemoryOrganizationStore();
    limiter = new FakeLimiter();
    service = new OrganizationService(store, limiter);
  });

  async function school() {
    return service.create(OWNER, '  আলোর পাঠশালা ', 'school');
  }

  it('makes the creator the active owner and shows them the join code', async () => {
    const context = await school();
    expect(context.role).toBe('owner');
    expect(context.status).toBe('active');
    expect(context.organization.name).toBe('আলোর পাঠশালা');
    expect(context.organization.joinCode).toMatch(/^[A-Z2-9]{8}$/);
  });

  it('rejects an empty name', async () => {
    await expect(service.create(OWNER, '   ', 'shop')).rejects.toThrow('name_required');
  });

  it('turns a join code into a pending request that grants nothing yet', async () => {
    const org = await school();
    const result = await service.join(
      STUDENT,
      org.organization.joinCode!.toLowerCase(),
      'student',
    );
    expect(result.status).toBe('requested');
    if (result.status !== 'requested') return;
    expect(result.context.status).toBe('pending');
    expect(result.context.organization.joinCode).toBeNull();
    await expect(service.members(STUDENT, org.organization.id)).rejects.toBeInstanceOf(
      NotFoundException,
    );
  });

  it('answers not_found for unknown codes and rate_limited past the limit', async () => {
    expect((await service.join(STUDENT, 'ZZZZZZZZ', 'student')).status).toBe('not_found');
    limiter.allow = false;
    expect((await service.join(STUDENT, 'ZZZZZZZZ', 'student')).status).toBe(
      'rate_limited',
    );
  });

  it('does not duplicate a request or downgrade an active member', async () => {
    const org = await school();
    const code = org.organization.joinCode!;
    await service.join(STUDENT, code, 'student');
    expect((await service.join(STUDENT, code, 'teacher')).status).toBe('already_member');
    expect((await service.join(OWNER, code, 'student')).status).toBe('already_member');
    const owner = await service.contexts(OWNER);
    expect(owner[0].role).toBe('owner');
  });

  it('lets the owner approve, then the member sees the active context', async () => {
    const org = await school();
    store.setProfile(STUDENT, 'রিমা', 'rima@example.test');
    await service.join(STUDENT, org.organization.joinCode!, 'student');
    const pending = await service.members(OWNER, org.organization.id, 'pending');
    expect(pending).toHaveLength(1);
    expect(pending[0].displayName).toBe('রিমা');

    await service.decide(OWNER, org.organization.id, pending[0].membershipId, 'approve');
    const contexts = await service.contexts(STUDENT);
    expect(contexts).toHaveLength(1);
    expect(contexts[0].status).toBe('active');
    expect(contexts[0].role).toBe('student');
  });

  it('keeps one account across many organizations in different roles', async () => {
    const schoolOrg = await school();
    const shop = await service.create(STUDENT, 'রিমা স্টোর', 'shop');
    await service.join(STUDENT, schoolOrg.organization.joinCode!, 'student');
    await service.join(OWNER, shop.organization.joinCode!, 'customer');
    const contexts = await service.contexts(STUDENT);
    expect(contexts.map((c) => c.role).sort()).toEqual(['owner', 'student']);
  });

  it('refuses member administration to non-managers with the same answer', async () => {
    const org = await school();
    await service.join(STUDENT, org.organization.joinCode!, 'student');
    const [request] = await service.members(OWNER, org.organization.id, 'pending');
    await expect(
      service.decide(STRANGER, org.organization.id, request.membershipId, 'approve'),
    ).rejects.toBeInstanceOf(NotFoundException);
    await expect(service.members(STRANGER, 'org-missing')).rejects.toBeInstanceOf(
      NotFoundException,
    );
    await expect(
      service.rotateJoinCode(STUDENT, org.organization.id),
    ).rejects.toBeInstanceOf(NotFoundException);
  });

  it('never changes the owner through member decisions', async () => {
    const org = await school();
    await expect(
      service.decide(OWNER, org.organization.id, org.membershipId, 'remove'),
    ).rejects.toBeInstanceOf(ForbiddenException);
  });

  it('only approves or rejects pending requests', async () => {
    const org = await school();
    await service.join(STUDENT, org.organization.joinCode!, 'student');
    const [request] = await service.members(OWNER, org.organization.id, 'pending');
    await service.decide(OWNER, org.organization.id, request.membershipId, 'approve');
    await expect(
      service.decide(OWNER, org.organization.id, request.membershipId, 'reject'),
    ).rejects.toBeInstanceOf(ConflictException);
  });

  it('lets a removed member ask again and hides removed contexts', async () => {
    const org = await school();
    const code = org.organization.joinCode!;
    await service.join(STUDENT, code, 'student');
    const [request] = await service.members(OWNER, org.organization.id, 'pending');
    await service.decide(OWNER, org.organization.id, request.membershipId, 'approve');
    await service.decide(OWNER, org.organization.id, request.membershipId, 'remove');
    expect(await service.contexts(STUDENT)).toEqual([]);
    expect((await service.join(STUDENT, code, 'guardian')).status).toBe('requested');
    const [again] = await service.members(OWNER, org.organization.id, 'pending');
    expect(again.role).toBe('guardian');
  });

  it('rotates the join code so the old one stops working', async () => {
    const org = await school();
    const old = org.organization.joinCode!;
    const rotated = await service.rotateJoinCode(OWNER, org.organization.id);
    expect(rotated.joinCode).not.toBe(old);
    expect((await service.join(STUDENT, old, 'student')).status).toBe('not_found');
  });
});
