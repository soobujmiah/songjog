/**
 * LMS module (Songjog). Owns course, lesson, enrollment and lesson_progress
 * (migration 003). No other module reads these tables directly.
 */

import { Module } from '@nestjs/common';

import { LmsController } from './lms.controller';
import { LmsRepository } from './lms.repository';
import { LmsService } from './lms.service';
import { LMS_STORE } from './lms.store';

@Module({
  controllers: [LmsController],
  providers: [
    LmsRepository,
    LmsService,
    { provide: LMS_STORE, useExisting: LmsRepository },
  ],
})
export class LmsModule {}
