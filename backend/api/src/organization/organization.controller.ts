/**
 * Organization HTTP surface. Every route needs a session (global guard);
 * the caller id always comes from the verified session.
 */

import {
  Body,
  Controller,
  Get,
  HttpCode,
  HttpException,
  HttpStatus,
  NotFoundException,
  Param,
  ParseUUIDPipe,
  Post,
  Query,
} from '@nestjs/common';

import { AuthenticatedCaller } from '../common/auth/auth.guard';
import { Caller } from '../common/auth/caller.decorator';

import {
  CreateOrganizationDto,
  JoinOrganizationDto,
  MemberQueryDto,
} from './dto/organization.dto';
import { OrganizationService } from './organization.service';

@Controller('orgs')
export class OrganizationController {
  constructor(private readonly orgs: OrganizationService) {}

  @Post()
  @HttpCode(201)
  create(@Body() dto: CreateOrganizationDto, @Caller() caller: AuthenticatedCaller) {
    return this.orgs.create(caller.userId, dto.name, dto.orgType);
  }

  /** Every organization the caller belongs to, with role and status. */
  @Get('mine')
  mine(@Caller() caller: AuthenticatedCaller) {
    return this.orgs.contexts(caller.userId);
  }

  @Post('join')
  @HttpCode(200)
  async join(@Body() dto: JoinOrganizationDto, @Caller() caller: AuthenticatedCaller) {
    const result = await this.orgs.join(caller.userId, dto.code, dto.role);
    if (result.status === 'not_found') {
      throw new NotFoundException('error.org.join_code_not_found');
    }
    if (result.status === 'rate_limited') {
      throw new HttpException(
        {
          message: 'error.org.join_rate_limited',
          retryAfterSeconds: result.retryAfterSeconds,
        },
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }
    return result;
  }

  @Get(':orgId/members')
  members(
    @Param('orgId', ParseUUIDPipe) orgId: string,
    @Query() query: MemberQueryDto,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.orgs.members(caller.userId, orgId, query.status);
  }

  @Post(':orgId/members/:membershipId/approve')
  @HttpCode(200)
  approve(
    @Param('orgId', ParseUUIDPipe) orgId: string,
    @Param('membershipId', ParseUUIDPipe) membershipId: string,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.orgs.decide(caller.userId, orgId, membershipId, 'approve');
  }

  @Post(':orgId/members/:membershipId/reject')
  @HttpCode(200)
  reject(
    @Param('orgId', ParseUUIDPipe) orgId: string,
    @Param('membershipId', ParseUUIDPipe) membershipId: string,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.orgs.decide(caller.userId, orgId, membershipId, 'reject');
  }

  @Post(':orgId/members/:membershipId/remove')
  @HttpCode(200)
  remove(
    @Param('orgId', ParseUUIDPipe) orgId: string,
    @Param('membershipId', ParseUUIDPipe) membershipId: string,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.orgs.decide(caller.userId, orgId, membershipId, 'remove');
  }

  @Post(':orgId/join-code')
  @HttpCode(200)
  rotateJoinCode(
    @Param('orgId', ParseUUIDPipe) orgId: string,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.orgs.rotateJoinCode(caller.userId, orgId);
  }
}
