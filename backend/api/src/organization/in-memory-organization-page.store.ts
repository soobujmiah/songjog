/** In-memory OrganizationPageStore for unit tests. */

import {
  OrganizationPageStore,
  PageFields,
  PageListing,
  PageRecord,
} from './organization-page.types';

export class InMemoryOrganizationPageStore implements OrganizationPageStore {
  private pages = new Map<string, PageRecord>();

  /** Seller role id to the user who owns it. */
  readonly sellerRoles = new Map<string, string>();

  constructor(
    private readonly organizations: () => ReadonlyArray<{
      id: string;
      name: string;
      orgType: string;
    }>,
  ) {}

  async findPage(organizationId: string): Promise<PageRecord | null> {
    return this.pages.get(organizationId) ?? null;
  }

  async savePage(organizationId: string, fields: PageFields): Promise<PageRecord> {
    const record: PageRecord = { ...fields, organizationId, updatedAt: new Date() };
    this.pages.set(organizationId, record);
    return record;
  }

  async isOwnSellerRole(roleId: string, userId: string): Promise<boolean> {
    return this.sellerRoles.get(roleId) === userId;
  }

  async searchPublished(query: string, limit: number): Promise<PageListing[]> {
    const needle = query.toLowerCase();
    return this.organizations()
      .filter((org) => this.pages.get(org.id)?.published)
      .filter((org) => org.name.toLowerCase().includes(needle))
      .sort((a, b) => a.name.localeCompare(b.name))
      .slice(0, limit)
      .map((org) => ({
        organizationId: org.id,
        name: org.name,
        orgType: org.orgType,
        address: this.pages.get(org.id)?.address ?? null,
      }));
  }
}
