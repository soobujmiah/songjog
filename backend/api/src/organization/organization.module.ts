/**
 * Organization module (Songjog). Owns organization and membership
 * (migration 005). No other module reads these tables directly.
 */

import { Module } from '@nestjs/common';

import { OrganizationPageController } from './organization-page.controller';
import { OrganizationPageRepository } from './organization-page.repository';
import { OrganizationPageService } from './organization-page.service';
import { ORGANIZATION_PAGE_STORE } from './organization-page.types';
import { OrganizationController } from './organization.controller';
import { OrganizationRepository } from './organization.repository';
import { OrganizationService } from './organization.service';
import { ORGANIZATION_STORE } from './organization.store';

@Module({
  controllers: [OrganizationController, OrganizationPageController],
  providers: [
    OrganizationRepository,
    OrganizationService,
    { provide: ORGANIZATION_STORE, useExisting: OrganizationRepository },
    OrganizationPageRepository,
    OrganizationPageService,
    { provide: ORGANIZATION_PAGE_STORE, useExisting: OrganizationPageRepository },
  ],
})
export class OrganizationModule {}
