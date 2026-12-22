/**
 * Admin KYC decision request. The reviewer comes from the session, never
 * from this body.
 */

import { IsIn, IsOptional, IsString } from 'class-validator';

export class DecideKycDto {
  @IsIn(['verified', 'rejected'])
  decision!: 'verified' | 'rejected';

  @IsOptional()
  @IsString()
  reasonKey?: string;
}
