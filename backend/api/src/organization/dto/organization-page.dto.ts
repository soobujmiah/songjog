/**
 * Organization page request DTOs. Omitted fields keep their current value;
 * an empty string clears one. Unknown properties are rejected globally.
 */

import {
  IsBoolean,
  IsOptional,
  IsString,
  Length,
  Matches,
  MaxLength,
} from 'class-validator';

export class UpdateOrganizationPageDto {
  @IsOptional()
  @IsString()
  @MaxLength(120)
  tagline?: string;

  @IsOptional()
  @IsString()
  @MaxLength(4000)
  about?: string;

  @IsOptional()
  @IsString()
  @MaxLength(500)
  address?: string;

  @IsOptional()
  @IsString()
  @Matches(/^(\+?[0-9 ]{6,20})?$/)
  phone?: string;

  @IsOptional()
  @IsString()
  @Matches(/^(\+?[0-9 ]{6,20})?$/)
  whatsapp?: string;

  @IsOptional()
  @IsString()
  @MaxLength(254)
  email?: string;

  @IsOptional()
  @IsString()
  @MaxLength(500)
  openingHours?: string;

  @IsOptional()
  @IsString()
  @Matches(/^(https:\/\/\S+)?$/)
  facebookUrl?: string;

  @IsOptional()
  @IsString()
  @Matches(/^(https:\/\/\S+)?$/)
  mapUrl?: string;

  @IsOptional()
  @IsString()
  @Matches(/^(https:\/\/\S+)?$/)
  logoUrl?: string;

  @IsOptional()
  @IsString()
  @Matches(/^(https:\/\/\S+)?$/)
  coverUrl?: string;

  @IsOptional()
  @IsString()
  @Matches(/^(#[0-9A-Fa-f]{6})?$/)
  themeColor?: string;

  @IsOptional()
  @IsBoolean()
  published?: boolean;
}

export class PageSearchDto {
  @IsString()
  @Length(0, 100)
  q!: string;
}
