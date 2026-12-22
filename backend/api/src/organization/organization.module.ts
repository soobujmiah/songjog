/**
 * Organization module (Songjog). Owns organization and membership
 * (migration 005). No other module reads these tables directly.
 */

import { Module } from '@nestjs/common';

import { OrganizationController } from './organization.controller';
import { OrganizationRepository } from './organization.repository';
import { OrganizationService } from './organization.service';
import { ORGANIZATION_STORE } from './organization.store';

@Module({
  controllers: [OrganizationController],
  providers: [
    OrganizationRepository,
    OrganizationService,
    { provide: ORGANIZATION_STORE, useExisting: OrganizationRepository },
  ],
})
export class OrganizationModule {}
