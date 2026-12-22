/**
 * Organization request DTOs. Unknown properties are rejected globally
 * (main.ts: forbidNonWhitelisted), so a client cannot send `role: 'owner'`
 * or a `status` and have it applied.
 */

import { IsIn, IsOptional, IsString, Length, Matches } from 'class-validator';

import { JOINABLE_ROLES, JoinableRole } from '../organization.types';

export class CreateOrganizationDto {
  @IsString()
  @Length(1, 200)
  name!: string;

  /** The Songjog business type key, e.g. `school`, `shop`, `hospital`. */
  @IsString()
  @Matches(/^[a-zA-Z]{2,40}$/)
  orgType!: string;
}

export class JoinOrganizationDto {
  /** Spaces and dashes are ignored; letters are case-insensitive. */
  @IsString()
  @Length(8, 16)
  code!: string;

  @IsIn(JOINABLE_ROLES)
  role!: JoinableRole;
}

export class MemberQueryDto {
  @IsOptional()
  @IsIn(['pending', 'active', 'rejected', 'removed'])
  status?: 'pending' | 'active' | 'rejected' | 'removed';
}
