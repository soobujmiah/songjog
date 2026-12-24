/**
 * Central account endpoints: Google sign-in (public) and the caller's own
 * profile (session required).
 */

import {
  Body,
  Controller,
  Get,
  HttpCode,
  NotFoundException,
  Post,
  Req,
} from '@nestjs/common';
import { Request } from 'express';

import { AuthenticatedCaller } from '../common/auth/auth.guard';
import { Caller } from '../common/auth/caller.decorator';
import { Public } from '../common/auth/public.decorator';

import { GoogleSignInDto } from './dto/google-sign-in.dto';
import { GoogleAuthService } from './google-auth.service';

@Controller('auth')
export class GoogleAuthController {
  constructor(private readonly google: GoogleAuthService) {}

  @Public()
  @Post('google')
  @HttpCode(200)
  async signIn(@Body() dto: GoogleSignInDto, @Req() request: Request) {
    return this.google.signIn(dto.idToken, request.ip ?? 'unknown');
  }

  @Get('me')
  async me(@Caller() caller: AuthenticatedCaller) {
    const profile = await this.google.profile(caller.userId);
    if (!profile) throw new NotFoundException('error.auth.account_not_found');
    return profile;
  }
}
