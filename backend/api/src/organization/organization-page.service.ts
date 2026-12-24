/**
 * An organization's public page: what a person sees when they open a shop,
 * school or hospital in the app.
 *
 * Only active owners and admins of the organization may change it; anyone
 * may read it once it is published. An unpublished page is visible only to
 * those who can manage it, and reads as not found to everyone else.
 */

import {
  BadRequestException,
  ForbiddenException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import { ORGANIZATION_STORE, OrganizationStore } from './organization.store';
import { canManage } from './organization.types';
import {
  EMPTY_PAGE,
  ORGANIZATION_PAGE_STORE,
  OrganizationPageStore,
  PageFields,
  PageListing,
} from './organization-page.types';

export interface PageView extends PageFields {
  readonly organizationId: string;
  readonly name: string;
  readonly orgType: string;
  /** True when the caller may edit this page. */
  readonly canEdit: boolean;
}

export interface PageInput {
  readonly tagline?: string | null;
  readonly about?: string | null;
  readonly address?: string | null;
  readonly phone?: string | null;
  readonly whatsapp?: string | null;
  readonly email?: string | null;
  readonly openingHours?: string | null;
  readonly facebookUrl?: string | null;
  readonly mapUrl?: string | null;
  readonly logoUrl?: string | null;
  readonly coverUrl?: string | null;
  readonly themeColor?: string | null;
  readonly shopRoleId?: string | null;
  readonly published?: boolean;
}

const SEARCH_LIMIT = 30;

function clean(value: string | null | undefined): string | null {
  const trimmed = value?.trim() ?? '';
  return trimmed.length === 0 ? null : trimmed;
}

@Injectable()
export class OrganizationPageService {
  constructor(
    @Inject(ORGANIZATION_STORE) private readonly orgs: OrganizationStore,
    @Inject(ORGANIZATION_PAGE_STORE) private readonly pages: OrganizationPageStore,
  ) {}

  /** The page as [callerUserId] may see it; null caller is a visitor. */
  async page(organizationId: string, callerUserId: string | null): Promise<PageView> {
    const org = await this.orgs.findById(organizationId);
    if (!org) {
      throw new NotFoundException('error.org_page.not_found');
    }
    const editor =
      callerUserId !== null &&
      canManage(await this.orgs.membershipOf(organizationId, callerUserId));
    const page = await this.pages.findPage(organizationId);
    if (!editor && !page?.published) {
      throw new NotFoundException('error.org_page.not_found');
    }
    const fields: PageFields = page ?? EMPTY_PAGE;
    return {
      ...fields,
      organizationId,
      name: org.name,
      orgType: org.orgType,
      canEdit: editor,
    };
  }

  async update(
    callerUserId: string,
    organizationId: string,
    input: PageInput,
  ): Promise<PageView> {
    const org = await this.orgs.findById(organizationId);
    if (!org) {
      throw new NotFoundException('error.org_page.not_found');
    }
    if (!canManage(await this.orgs.membershipOf(organizationId, callerUserId))) {
      throw new ForbiddenException('error.org_page.not_allowed');
    }
    const current = (await this.pages.findPage(organizationId)) ?? EMPTY_PAGE;
    const pick = (key: keyof PageInput, now: string | null) =>
      key in input ? clean(input[key] as string | null | undefined) : now;
    const fields: PageFields = {
      tagline: pick('tagline', current.tagline),
      about: pick('about', current.about),
      address: pick('address', current.address),
      phone: pick('phone', current.phone),
      whatsapp: pick('whatsapp', current.whatsapp),
      email: pick('email', current.email),
      openingHours: pick('openingHours', current.openingHours),
      facebookUrl: pick('facebookUrl', current.facebookUrl),
      mapUrl: pick('mapUrl', current.mapUrl),
      logoUrl: pick('logoUrl', current.logoUrl),
      coverUrl: pick('coverUrl', current.coverUrl),
      themeColor: pick('themeColor', current.themeColor),
      shopRoleId: pick('shopRoleId', current.shopRoleId),
      published: input.published ?? current.published,
    };
    // Only someone's own seller role can be linked, so a page never shows
    // another seller's listings as its own.
    if (fields.shopRoleId !== null && fields.shopRoleId !== current.shopRoleId) {
      const own = await this.pages.isOwnSellerRole(fields.shopRoleId, callerUserId);
      if (!own) {
        throw new BadRequestException('error.org_page.not_your_seller_role');
      }
    }
    const links = [fields.facebookUrl, fields.mapUrl, fields.logoUrl, fields.coverUrl];
    for (const url of links) {
      if (url !== null && !url.startsWith('https://')) {
        throw new BadRequestException('error.org_page.https_only');
      }
    }
    for (const number of [fields.phone, fields.whatsapp]) {
      if (number !== null && !/^\+?[0-9 ]{6,20}$/.test(number)) {
        throw new BadRequestException('error.org_page.invalid_phone');
      }
    }
    if (fields.themeColor !== null && !/^#[0-9A-Fa-f]{6}$/.test(fields.themeColor)) {
      throw new BadRequestException('error.org_page.invalid_color');
    }
    await this.pages.savePage(organizationId, fields, callerUserId);
    return this.page(organizationId, callerUserId);
  }

  async search(query: string): Promise<PageListing[]> {
    const trimmed = query.trim();
    if (trimmed.length < 2) {
      return [];
    }
    return this.pages.searchPublished(trimmed.slice(0, 100), SEARCH_LIMIT);
  }
}
