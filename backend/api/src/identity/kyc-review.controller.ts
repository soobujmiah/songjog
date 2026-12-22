/**
 * Admin KYC review HTTP surface.
 *
 * Behind the default global guard (signed-in callers only); KycReviewService
 * then checks the caller against the platform admin list.
 */

import {
  Body,
  Controller,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Post,
} from '@nestjs/common';

import { AuthenticatedCaller } from '../common/auth/auth.guard';
import { Caller } from '../common/auth/caller.decorator';

import { DecideKycDto } from './dto/decide-kyc.dto';
import { PendingKyc } from './kyc-review.repository';
import { DecidedKyc, KycReviewService } from './kyc-review.service';

@Controller('admin/kyc')
export class KycReviewController {
  constructor(private readonly reviews: KycReviewService) {}

  @Get('pending')
  async pending(@Caller() caller: AuthenticatedCaller): Promise<PendingKyc[]> {
    return this.reviews.pending(caller.userId);
  }

  @Post(':roleId/decision')
  @HttpCode(200)
  async decide(
    @Param('roleId', new ParseUUIDPipe()) roleId: string,
    @Body() dto: DecideKycDto,
    @Caller() caller: AuthenticatedCaller,
  ): Promise<DecidedKyc> {
    return this.reviews.decide({
      reviewerUserId: caller.userId,
      roleId,
      decision: dto.decision,
      reasonKey: dto.reasonKey ?? null,
    });
  }
}
