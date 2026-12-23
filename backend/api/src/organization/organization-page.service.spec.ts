/**
 * Organization page tests (no database): only owners and admins edit,
 * nobody else sees an unpublished page, and search lists published pages.
 */

import {
  BadRequestException,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';

import { RateLimitDecision, RateLimiter } from '../common/rate-limit/rate-limiter';

import { InMemoryOrganizationPageStore } from './in-memory-organization-page.store';
import { InMemoryOrganizationStore } from './in-memory-organization.store';
import { escapeLike } from './organization-page.repository';
import { OrganizationPageService } from './organization-page.service';
import { OrganizationService } from './organization.service';

const OWNER = 'user-owner';
const STAFF = 'user-staff';
const VISITOR = 'user-visitor';

class AllowAll implements RateLimiter {
  async hit(): Promise<RateLimitDecision> {
    return { allowed: true, remaining: 99, resetSeconds: 0 };
  }
}

describe('OrganizationPageService', () => {
  let orgs: OrganizationService;
  let pages: OrganizationPageService;
  let orgId: string;
  let pageStore: InMemoryOrganizationPageStore;

  beforeEach(async () => {
    const store = new InMemoryOrganizationStore();
    orgs = new OrganizationService(store, new AllowAll());
    pageStore = new InMemoryOrganizationPageStore(() => store.allOrganizations());
    pages = new OrganizationPageService(store, pageStore);
    const created = await orgs.create(OWNER, 'রহিম ফার্মেসি', 'pharmacy');
    orgId = created.organization.id;
    const joined = await orgs.join(STAFF, created.organization.joinCode!, 'staff');
    if (joined.status === 'requested') {
      await orgs.decide(OWNER, orgId, joined.context.membershipId, 'approve');
    }
  });

  it('hides an unpublished page from visitors but shows the owner a draft', async () => {
    await expect(pages.page(orgId, null)).rejects.toBeInstanceOf(NotFoundException);
    await expect(pages.page(orgId, VISITOR)).rejects.toBeInstanceOf(NotFoundException);
    const draft = await pages.page(orgId, OWNER);
    expect(draft).toMatchObject({
      name: 'রহিম ফার্মেসি',
      published: false,
      canEdit: true,
    });
  });

  it('lets the owner fill in and publish the page, then anyone can read it', async () => {
    const saved = await pages.update(OWNER, orgId, {
      about: '  ২৪ ঘণ্টা খোলা ওষুধের দোকান ',
      address: 'মিরপুর ১০, ঢাকা',
      phone: '+880 1711 000000',
      openingHours: 'প্রতিদিন সকাল ৮টা থেকে রাত ১১টা',
      facebookUrl: 'https://facebook.com/rahim',
      whatsapp: '+8801711000000',
      themeColor: '#0F766E',
      tagline: 'সব ওষুধ এক জায়গায়',
    });
    expect(saved.themeColor).toBe('#0F766E');
    expect(saved.about).toBe('২৪ ঘণ্টা খোলা ওষুধের দোকান');
    expect(saved.published).toBe(false);

    await pages.update(OWNER, orgId, { published: true });
    const visitorView = await pages.page(orgId, null);
    expect(visitorView).toMatchObject({
      address: 'মিরপুর ১০, ঢাকা',
      published: true,
      canEdit: false,
    });

    await pages.update(OWNER, orgId, { about: '' });
    expect((await pages.page(orgId, null)).about).toBeNull();
    expect((await pages.page(orgId, null)).address).toBe('মিরপুর ১০, ঢাকা');
  });

  it('refuses edits from non-managers and bad links, numbers or colours', async () => {
    await expect(pages.update(STAFF, orgId, { about: 'x' })).rejects.toBeInstanceOf(
      ForbiddenException,
    );
    await expect(pages.update(VISITOR, orgId, { about: 'x' })).rejects.toBeInstanceOf(
      ForbiddenException,
    );
    await expect(
      pages.update(OWNER, orgId, { facebookUrl: 'http://facebook.com/x' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(pages.update(OWNER, orgId, { phone: 'call me' })).rejects.toBeInstanceOf(
      BadRequestException,
    );
    await expect(
      pages.update(OWNER, orgId, { themeColor: 'teal' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      pages.update(OWNER, orgId, { logoUrl: 'http://drive.example/logo.png' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      pages.update(OWNER, '00000000-0000-4000-8000-000000000000', { about: 'x' }),
    ).rejects.toBeInstanceOf(NotFoundException);
  });

  it('searches published pages only, by name', async () => {
    expect(await pages.search('ফার্মেসি')).toEqual([]);
    await pages.update(OWNER, orgId, { published: true, address: 'মিরপুর' });
    expect(await pages.search('ফার্মে')).toEqual([
      {
        organizationId: orgId,
        name: 'রহিম ফার্মেসি',
        orgType: 'pharmacy',
        address: 'মিরপুর',
      },
    ]);
    expect(await pages.search('x')).toEqual([]);
  });

  it('escapes LIKE wildcards so a query matches literally', () => {
    expect(escapeLike('50%_off\\')).toBe('50\\%\\_off\\\\');
  });

  it("links only the editor's own seller role to the page", async () => {
    pageStore.sellerRoles.set('role-owner-shop', OWNER);
    pageStore.sellerRoles.set('role-staff-shop', STAFF);

    await expect(
      pages.update(OWNER, orgId, { shopRoleId: 'role-staff-shop' }),
    ).rejects.toBeInstanceOf(BadRequestException);

    const linked = await pages.update(OWNER, orgId, { shopRoleId: 'role-owner-shop' });
    expect(linked.shopRoleId).toBe('role-owner-shop');

    // Editing other fields keeps the link without checking it again.
    const edited = await pages.update(OWNER, orgId, { tagline: 'নতুন' });
    expect(edited.shopRoleId).toBe('role-owner-shop');

    const unlinked = await pages.update(OWNER, orgId, { shopRoleId: '' });
    expect(unlinked.shopRoleId).toBeNull();
  });
});
