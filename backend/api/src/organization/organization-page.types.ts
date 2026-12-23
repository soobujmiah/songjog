/** An organization's public page (migration 008). */

export interface PageFields {
  readonly tagline: string | null;
  readonly about: string | null;
  readonly address: string | null;
  readonly phone: string | null;
  readonly whatsapp: string | null;
  readonly email: string | null;
  readonly openingHours: string | null;
  readonly facebookUrl: string | null;
  readonly mapUrl: string | null;
  readonly logoUrl: string | null;
  readonly coverUrl: string | null;
  readonly themeColor: string | null;
  /** The owner's own seller role whose active listings the page shows. */
  readonly shopRoleId: string | null;
  readonly published: boolean;
}

export interface PageRecord extends PageFields {
  readonly organizationId: string;
  readonly updatedAt: Date;
}

/** A published page as listed in search, with its organization. */
export interface PageListing {
  readonly organizationId: string;
  readonly name: string;
  readonly orgType: string;
  readonly address: string | null;
}

export const ORGANIZATION_PAGE_STORE = Symbol('ORGANIZATION_PAGE_STORE');

export interface OrganizationPageStore {
  findPage(organizationId: string): Promise<PageRecord | null>;
  savePage(
    organizationId: string,
    fields: PageFields,
    updatedBy: string,
  ): Promise<PageRecord>;
  /** True when [roleId] is a seller (merchant) role of [userId]. */
  isOwnSellerRole(roleId: string, userId: string): Promise<boolean>;
  /** Published pages whose organization name contains [query], A to Z. */
  searchPublished(query: string, limit: number): Promise<PageListing[]>;
}

export const EMPTY_PAGE: PageFields = {
  tagline: null,
  about: null,
  address: null,
  phone: null,
  whatsapp: null,
  email: null,
  openingHours: null,
  facebookUrl: null,
  mapUrl: null,
  logoUrl: null,
  coverUrl: null,
  themeColor: null,
  shopRoleId: null,
  published: false,
};
