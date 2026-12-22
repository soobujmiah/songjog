/**
 * Identity module. Owns `app_user`, `role`, `user_saved_location`.
 *
 * Phase 1 exposes only the merchant lookup that `order` needs. Auth, OTP and
 * NID KYC submission land here too.
 */

import { Module } from '@nestjs/common';

import { MERCHANT_PORT } from '../common/ports/merchant.port';

import { AuthController } from './auth.controller';
import { AuthService } from './auth.service';
import { GoogleAuthController } from './google-auth.controller';
import { GoogleAuthService, googleJwksProvider } from './google-auth.service';
import { KycController } from './kyc.controller';
import { KycService } from './kyc.service';
import { KycReviewController } from './kyc-review.controller';
import { KycReviewRepository } from './kyc-review.repository';
import { KycReviewService } from './kyc-review.service';
import { MerchantAdapter } from './merchant.adapter';
import { MerchantOnboardingController } from './merchant-onboarding.controller';
import { MerchantOnboardingService } from './merchant-onboarding.service';
import { OtpStore } from './otp.store';
import { UserRepository } from './user.repository';

@Module({
  controllers: [
    AuthController,
    GoogleAuthController,
    MerchantOnboardingController,
    KycController,
    KycReviewController,
  ],
  providers: [
    MerchantAdapter,
    AuthService,
    GoogleAuthService,
    googleJwksProvider,
    MerchantOnboardingService,
    KycService,
    KycReviewService,
    KycReviewRepository,
    OtpStore,
    UserRepository,
    { provide: MERCHANT_PORT, useExisting: MerchantAdapter },
  ],
  exports: [MERCHANT_PORT],
})
export class IdentityModule {}
