/**
 * Organization page repository (PostgreSQL, migration 008). All parameters
 * are bound; search escapes LIKE wildcards in the query.
 */

import { Inject, Injectable } from '@nestjs/common';
import { Pool } from 'pg';

import { PG_POOL } from '../common/database/pg.provider';

import {
  OrganizationPageStore,
  PageFields,
  PageListing,
  PageRecord,
} from './organization-page.types';

interface PageRow {
  organization_id: string;
  tagline: string | null;
  about: string | null;
  address: string | null;
  phone: string | null;
  whatsapp: string | null;
  email: string | null;
  opening_hours: string | null;
  facebook_url: string | null;
  map_url: string | null;
  logo_url: string | null;
  cover_url: string | null;
  theme_color: string | null;
  shop_role_id: string | null;
  published: boolean;
  updated_at: Date;
}

const PAGE_COLUMNS = `organization_id, tagline, about, address, phone, whatsapp, email,
  opening_hours, facebook_url, map_url, logo_url, cover_url, theme_color, shop_role_id,
  published, updated_at`;

function toPage(row: PageRow): PageRecord {
  return {
    organizationId: row.organization_id,
    tagline: row.tagline,
    about: row.about,
    address: row.address,
    phone: row.phone,
    whatsapp: row.whatsapp,
    email: row.email,
    openingHours: row.opening_hours,
    facebookUrl: row.facebook_url,
    mapUrl: row.map_url,
    logoUrl: row.logo_url,
    coverUrl: row.cover_url,
    themeColor: row.theme_color,
    shopRoleId: row.shop_role_id,
    published: row.published,
    updatedAt: row.updated_at,
  };
}

/** Escapes %, _ and \ so a query is matched literally inside ILIKE. */
export function escapeLike(query: string): string {
  return query.replace(/[\\%_]/g, (char) => `\\${char}`);
}

@Injectable()
export class OrganizationPageRepository implements OrganizationPageStore {
  constructor(@Inject(PG_POOL) private readonly pool: Pool) {}

  async findPage(organizationId: string): Promise<PageRecord | null> {
    const result = await this.pool.query<PageRow>(
      `SELECT ${PAGE_COLUMNS} FROM organization_page WHERE organization_id = $1`,
      [organizationId],
    );
    return result.rows[0] ? toPage(result.rows[0]) : null;
  }

  async savePage(
    organizationId: string,
    fields: PageFields,
    updatedBy: string,
  ): Promise<PageRecord> {
    const result = await this.pool.query<PageRow>(
      `INSERT INTO organization_page AS p (organization_id, tagline, about, address, phone,
         whatsapp, email, opening_hours, facebook_url, map_url, logo_url, cover_url,
         theme_color, published, updated_by, shop_role_id)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16)
       ON CONFLICT (organization_id) DO UPDATE SET
         tagline = EXCLUDED.tagline,
         about = EXCLUDED.about,
         address = EXCLUDED.address,
         phone = EXCLUDED.phone,
         whatsapp = EXCLUDED.whatsapp,
         email = EXCLUDED.email,
         opening_hours = EXCLUDED.opening_hours,
         facebook_url = EXCLUDED.facebook_url,
         map_url = EXCLUDED.map_url,
         logo_url = EXCLUDED.logo_url,
         cover_url = EXCLUDED.cover_url,
         theme_color = EXCLUDED.theme_color,
         published = EXCLUDED.published,
         shop_role_id = EXCLUDED.shop_role_id,
         updated_by = EXCLUDED.updated_by,
         updated_at = now()
       RETURNING ${PAGE_COLUMNS}`,
      [
        organizationId,
        fields.tagline,
        fields.about,
        fields.address,
        fields.phone,
        fields.whatsapp,
        fields.email,
        fields.openingHours,
        fields.facebookUrl,
        fields.mapUrl,
        fields.logoUrl,
        fields.coverUrl,
        fields.themeColor,
        fields.published,
        updatedBy,
        fields.shopRoleId,
      ],
    );
    return toPage(result.rows[0]);
  }

  async isOwnSellerRole(roleId: string, userId: string): Promise<boolean> {
    const result = await this.pool.query(
      `SELECT 1 FROM role WHERE id = $1 AND user_id = $2 AND type = 'merchant'`,
      [roleId, userId],
    );
    return (result.rowCount ?? 0) > 0;
  }

  async searchPublished(query: string, limit: number): Promise<PageListing[]> {
    const result = await this.pool.query<{
      organization_id: string;
      name: string;
      org_type: string;
      address: string | null;
    }>(
      `SELECT p.organization_id, o.name, o.org_type, p.address
         FROM organization_page p
         JOIN organization o ON o.id = p.organization_id
        WHERE p.published AND o.name ILIKE '%' || $1 || '%' ESCAPE '\\'
        ORDER BY o.name
        LIMIT $2`,
      [escapeLike(query), limit],
    );
    return result.rows.map((row) => ({
      organizationId: row.organization_id,
      name: row.name,
      orgType: row.org_type,
      address: row.address,
    }));
  }
}
