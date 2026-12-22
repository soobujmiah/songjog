/**
 * LMS request DTOs. Unknown properties are rejected globally
 * (main.ts: forbidNonWhitelisted), so a client cannot send `ownerUserId`
 * or `status` and have it applied.
 */

import { Type } from 'class-transformer';
import {
  IsBoolean,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUrl,
  Length,
  Max,
  MaxLength,
  Min,
} from 'class-validator';

const LEVELS = ['beginner', 'intermediate', 'advanced'] as const;

export class CreateCourseDto {
  @IsString()
  @Length(1, 200)
  title!: string;

  @IsOptional()
  @IsString()
  @MaxLength(4000)
  summary?: string;

  @IsOptional()
  @IsString()
  @MaxLength(80)
  category?: string;

  @IsOptional()
  @IsIn(LEVELS)
  level?: (typeof LEVELS)[number];

  @IsOptional()
  @IsIn(['bn', 'en'])
  language?: 'bn' | 'en';

  /** Integer poisha. Paid enrollment stays unavailable until payments are wired. */
  @IsOptional()
  @IsInt()
  @Min(0)
  @Max(100_000_000)
  pricePoisha?: number;
}

export class UpdateCourseDto {
  @IsOptional()
  @IsString()
  @Length(1, 200)
  title?: string;

  @IsOptional()
  @IsString()
  @MaxLength(4000)
  summary?: string;

  @IsOptional()
  @IsString()
  @MaxLength(80)
  category?: string;

  @IsOptional()
  @IsIn(LEVELS)
  level?: (typeof LEVELS)[number];

  @IsOptional()
  @IsInt()
  @Min(0)
  @Max(100_000_000)
  pricePoisha?: number;
}

export class AddLessonDto {
  @IsString()
  @Length(1, 200)
  title!: string;

  @IsIn(['text', 'video'])
  kind!: 'text' | 'video';

  @IsOptional()
  @IsString()
  @MaxLength(100_000)
  body?: string;

  @IsOptional()
  @IsUrl({ protocols: ['https'], require_protocol: true })
  videoUrl?: string;

  @IsOptional()
  @IsUrl({ protocols: ['https'], require_protocol: true })
  resourceUrl?: string;

  @IsOptional()
  @IsInt()
  @Min(1)
  @Max(1440)
  durationMinutes?: number;

  @IsOptional()
  @IsBoolean()
  isPreview?: boolean;
}

export class CatalogQueryDto {
  @IsOptional()
  @IsString()
  @MaxLength(100)
  q?: string;

  @IsOptional()
  @IsString()
  @MaxLength(80)
  category?: string;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(50)
  limit?: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  offset?: number;
}
