/**
 * LMS HTTP surface.
 *
 * The published catalogue is public. Everything else requires a session
 * (global guard). The caller id always comes from the verified session.
 */

import {
  Body,
  Controller,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
} from '@nestjs/common';

import { AuthenticatedCaller } from '../common/auth/auth.guard';
import { Caller } from '../common/auth/caller.decorator';
import { Public } from '../common/auth/public.decorator';

import {
  AddLessonDto,
  CatalogQueryDto,
  CreateCourseDto,
  UpdateCourseDto,
} from './dto/lms.dto';
import { LmsService } from './lms.service';

@Controller('lms')
export class LmsController {
  constructor(private readonly lms: LmsService) {}

  @Public()
  @Get('courses')
  catalog(@Query() query: CatalogQueryDto) {
    return this.lms.catalog({
      search: query.q,
      category: query.category,
      limit: query.limit,
      offset: query.offset,
    });
  }

  /** Public outline of a published course (no lesson content). */
  @Public()
  @Get('courses/:courseId')
  course(@Param('courseId', ParseUUIDPipe) courseId: string) {
    return this.lms.courseDetail(courseId, null);
  }

  /** Same outline for a signed-in caller; owners also see their drafts. */
  @Get('my/courses/:courseId')
  myCourse(
    @Param('courseId', ParseUUIDPipe) courseId: string,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.lms.courseDetail(courseId, caller.userId);
  }

  @Get('teaching')
  teaching(@Caller() caller: AuthenticatedCaller) {
    return this.lms.teaching(caller.userId);
  }

  @Get('learning')
  learning(@Caller() caller: AuthenticatedCaller) {
    return this.lms.learning(caller.userId);
  }

  @Post('courses')
  @HttpCode(201)
  create(@Body() dto: CreateCourseDto, @Caller() caller: AuthenticatedCaller) {
    return this.lms.createCourse(caller.userId, dto);
  }

  @Patch('courses/:courseId')
  update(
    @Param('courseId', ParseUUIDPipe) courseId: string,
    @Body() dto: UpdateCourseDto,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.lms.updateCourse(caller.userId, courseId, dto);
  }

  @Post('courses/:courseId/lessons')
  @HttpCode(201)
  addLesson(
    @Param('courseId', ParseUUIDPipe) courseId: string,
    @Body() dto: AddLessonDto,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.lms.addLesson(caller.userId, courseId, dto);
  }

  @Post('courses/:courseId/publish')
  @HttpCode(200)
  publish(
    @Param('courseId', ParseUUIDPipe) courseId: string,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.lms.publish(caller.userId, courseId);
  }

  @Post('courses/:courseId/archive')
  @HttpCode(200)
  archive(
    @Param('courseId', ParseUUIDPipe) courseId: string,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.lms.archive(caller.userId, courseId);
  }

  @Post('courses/:courseId/enroll')
  @HttpCode(200)
  enroll(
    @Param('courseId', ParseUUIDPipe) courseId: string,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.lms.enroll(caller.userId, courseId);
  }

  @Get('courses/:courseId/progress')
  progress(
    @Param('courseId', ParseUUIDPipe) courseId: string,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.lms.progress(caller.userId, courseId);
  }

  @Get('courses/:courseId/lessons/:lessonId')
  lesson(
    @Param('courseId', ParseUUIDPipe) courseId: string,
    @Param('lessonId', ParseUUIDPipe) lessonId: string,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.lms.lesson(caller.userId, courseId, lessonId);
  }

  @Post('courses/:courseId/lessons/:lessonId/complete')
  @HttpCode(200)
  complete(
    @Param('courseId', ParseUUIDPipe) courseId: string,
    @Param('lessonId', ParseUUIDPipe) lessonId: string,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.lms.completeLesson(caller.userId, courseId, lessonId);
  }
}
