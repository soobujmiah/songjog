/**
 * LMS application service.
 *
 * Every decision uses the caller id from the verified session and records
 * loaded here; nothing in a request body can make a caller an owner or an
 * enrolled learner. Not-found and not-allowed are reported identically for
 * draft courses so ids of unpublished courses do not leak.
 */

import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import {
  canReadLesson,
  canViewCourse,
  decideEnrollment,
  decidePublish,
  progressPercent,
} from './domain/access';
import {
  CourseLevel,
  CourseRecord,
  EnrollmentRecord,
  LessonOutline,
  LessonRecord,
  toOutline,
} from './domain/lms.types';
import { CourseChanges, LMS_STORE, LmsStore, NewLesson } from './lms.store';

export interface CourseSummary {
  readonly id: string;
  readonly title: string;
  readonly summary: string | null;
  readonly category: string | null;
  readonly level: CourseLevel | null;
  readonly language: 'bn' | 'en';
  readonly pricePoisha: number;
  readonly isFree: boolean;
  readonly status: CourseRecord['status'];
  readonly lessonCount: number;
  readonly publishedAt: string | null;
}

export interface CourseDetail extends CourseSummary {
  readonly isOwner: boolean;
  readonly lessons: LessonOutline[];
}

export interface LessonContent extends LessonOutline {
  readonly body: string | null;
  readonly videoUrl: string | null;
  readonly resourceUrl: string | null;
  readonly completed: boolean;
}

export interface Progress {
  readonly courseId: string;
  readonly enrollmentStatus: EnrollmentRecord['status'];
  readonly completedLessonIds: string[];
  readonly totalLessons: number;
  readonly percent: number;
}

export type EnrollResult =
  | { readonly status: 'enrolled' | 'already_enrolled'; readonly progress: Progress }
  | { readonly status: 'payment_required'; readonly pricePoisha: number };

export interface CreateCourseCommand {
  readonly title: string;
  readonly summary?: string;
  readonly category?: string;
  readonly level?: CourseLevel;
  readonly language?: 'bn' | 'en';
  readonly pricePoisha?: number;
}

export type UpdateCourseCommand = CourseChanges;

export interface AddLessonCommand {
  readonly title: string;
  readonly kind: 'text' | 'video';
  readonly body?: string;
  readonly videoUrl?: string;
  /** A file link (for example a Google Drive PDF), https only. */
  readonly resourceUrl?: string;
  readonly durationMinutes?: number;
  readonly isPreview?: boolean;
}

export interface CatalogCommand {
  readonly search?: string;
  readonly category?: string;
  readonly limit?: number;
  readonly offset?: number;
}

function summarize(course: CourseRecord): CourseSummary {
  return {
    id: course.id,
    title: course.title,
    summary: course.summary,
    category: course.category,
    level: course.level,
    language: course.language,
    pricePoisha: course.pricePoisha,
    isFree: course.pricePoisha === 0,
    status: course.status,
    lessonCount: course.lessonCount,
    publishedAt: course.publishedAt ? course.publishedAt.toISOString() : null,
  };
}

function trimmedOrNull(value: string | undefined | null): string | null {
  if (value === undefined || value === null) return null;
  const trimmed = value.trim();
  return trimmed.length === 0 ? null : trimmed;
}

@Injectable()
export class LmsService {
  constructor(@Inject(LMS_STORE) private readonly store: LmsStore) {}

  async catalog(command: CatalogCommand): Promise<CourseSummary[]> {
    const limit = Math.min(Math.max(command.limit ?? 20, 1), 50);
    const offset = Math.max(command.offset ?? 0, 0);
    const courses = await this.store.listPublished({
      search: trimmedOrNull(command.search) ?? undefined,
      category: trimmedOrNull(command.category) ?? undefined,
      limit,
      offset,
    });
    return courses.map(summarize);
  }

  async courseDetail(courseId: string, userId: string | null): Promise<CourseDetail> {
    const course = await this.store.findCourse(courseId);
    if (course === null || !canViewCourse(course, userId)) {
      throw new NotFoundException('error.lms.course_not_found');
    }
    const lessons = await this.store.listLessons(courseId);
    return {
      ...summarize(course),
      isOwner: course.ownerUserId === userId,
      lessons: lessons.map(toOutline),
    };
  }

  async teaching(userId: string): Promise<CourseSummary[]> {
    return (await this.store.listOwned(userId)).map(summarize);
  }

  async createCourse(
    userId: string,
    command: CreateCourseCommand,
  ): Promise<CourseDetail> {
    const title = command.title.trim();
    if (title.length === 0) throw new BadRequestException('error.lms.title_required');
    const course = await this.store.insertCourse({
      ownerUserId: userId,
      title,
      summary: trimmedOrNull(command.summary),
      category: trimmedOrNull(command.category),
      level: command.level ?? null,
      language: command.language ?? 'bn',
      pricePoisha: command.pricePoisha ?? 0,
    });
    return { ...summarize(course), isOwner: true, lessons: [] };
  }

  async updateCourse(
    userId: string,
    courseId: string,
    command: UpdateCourseCommand,
  ): Promise<CourseDetail> {
    const course = await this.ownedCourse(userId, courseId);
    const priceChanged =
      command.pricePoisha !== undefined && command.pricePoisha !== course.pricePoisha;
    if (priceChanged && course.status !== 'draft') {
      // Learners enrolled under one price must not find it silently changed.
      throw new ConflictException('error.lms.price_locked_after_publish');
    }
    if (command.title !== undefined && command.title.trim().length === 0) {
      throw new BadRequestException('error.lms.title_required');
    }
    await this.store.updateCourse(courseId, {
      ...command,
      title: command.title?.trim(),
      summary: command.summary === undefined ? undefined : trimmedOrNull(command.summary),
      category:
        command.category === undefined ? undefined : trimmedOrNull(command.category),
    });
    return this.courseDetail(courseId, userId);
  }

  async addLesson(
    userId: string,
    courseId: string,
    command: AddLessonCommand,
  ): Promise<LessonOutline> {
    const course = await this.ownedCourse(userId, courseId);
    if (course.status === 'archived') {
      throw new ConflictException('error.lms.course_archived');
    }
    const lesson: NewLesson = {
      title: command.title.trim(),
      kind: command.kind,
      body: trimmedOrNull(command.body),
      videoUrl: command.kind === 'video' ? trimmedOrNull(command.videoUrl) : null,
      durationMinutes: command.durationMinutes ?? null,
      isPreview: command.isPreview ?? false,
      resourceUrl: trimmedOrNull(command.resourceUrl),
    };
    if (lesson.title.length === 0) {
      throw new BadRequestException('error.lms.title_required');
    }
    if (lesson.kind === 'text' && lesson.body === null) {
      throw new BadRequestException('error.lms.text_lesson_needs_body');
    }
    const httpsVideo = lesson.videoUrl !== null && lesson.videoUrl.startsWith('https://');
    if (lesson.kind === 'video' && !httpsVideo) {
      throw new BadRequestException('error.lms.video_lesson_needs_https_url');
    }
    if (lesson.resourceUrl !== null && !lesson.resourceUrl.startsWith('https://')) {
      throw new BadRequestException('error.lms.resource_needs_https_url');
    }
    return toOutline(await this.store.appendLesson(courseId, lesson));
  }

  async publish(userId: string, courseId: string): Promise<CourseDetail> {
    const course = await this.store.findCourse(courseId);
    switch (decidePublish(course, userId)) {
      case 'not_found':
        throw new NotFoundException('error.lms.course_not_found');
      case 'archived':
        throw new ConflictException('error.lms.course_archived');
      case 'needs_lessons':
        throw new ConflictException('error.lms.publish_needs_lessons');
      case 'publish':
        await this.store.setCourseStatus(courseId, 'published');
        return this.courseDetail(courseId, userId);
    }
  }

  async archive(userId: string, courseId: string): Promise<CourseDetail> {
    await this.ownedCourse(userId, courseId);
    await this.store.setCourseStatus(courseId, 'archived');
    return this.courseDetail(courseId, userId);
  }

  async enroll(userId: string, courseId: string): Promise<EnrollResult> {
    const course = await this.store.findCourse(courseId);
    const existing = course ? await this.store.findEnrollment(courseId, userId) : null;
    switch (decideEnrollment(course, existing)) {
      case 'not_found':
        throw new NotFoundException('error.lms.course_not_found');
      case 'payment_required':
        return { status: 'payment_required', pricePoisha: course!.pricePoisha };
      case 'already_enrolled':
        return {
          status: 'already_enrolled',
          progress: await this.progressFor(existing!),
        };
      case 'enroll': {
        const enrollment = await this.store.upsertActiveEnrollment(courseId, userId);
        return { status: 'enrolled', progress: await this.progressFor(enrollment) };
      }
    }
  }

  async lesson(
    userId: string,
    courseId: string,
    lessonId: string,
  ): Promise<LessonContent> {
    const course = await this.store.findCourse(courseId);
    const lesson = course ? await this.store.findLesson(courseId, lessonId) : null;
    if (course === null || lesson === null || !canViewCourse(course, userId)) {
      throw new NotFoundException('error.lms.lesson_not_found');
    }
    const enrollment = await this.store.findEnrollment(courseId, userId);
    if (!canReadLesson(course, lesson, userId, enrollment)) {
      throw new ForbiddenException('error.lms.enrollment_required');
    }
    const done = enrollment ? await this.store.completedLessonIds(enrollment.id) : [];
    const completed = done.includes(lessonId);
    return this.content(lesson, completed);
  }

  async completeLesson(
    userId: string,
    courseId: string,
    lessonId: string,
  ): Promise<Progress> {
    const course = await this.store.findCourse(courseId);
    const lesson = course ? await this.store.findLesson(courseId, lessonId) : null;
    if (course === null || lesson === null || course.status !== 'published') {
      throw new NotFoundException('error.lms.lesson_not_found');
    }
    const enrollment = await this.store.findEnrollment(courseId, userId);
    if (enrollment === null || enrollment.status === 'cancelled') {
      throw new ForbiddenException('error.lms.enrollment_required');
    }
    const updated = await this.store.completeLesson(enrollment, lessonId);
    return this.progressFor(updated);
  }

  async progress(userId: string, courseId: string): Promise<Progress> {
    const enrollment = await this.store.findEnrollment(courseId, userId);
    if (enrollment === null || enrollment.status === 'cancelled') {
      throw new NotFoundException('error.lms.not_enrolled');
    }
    return this.progressFor(enrollment);
  }

  async learning(userId: string): Promise<Array<CourseSummary & { progress: Progress }>> {
    const rows = await this.store.listLearning(userId);
    return rows.map((row) => ({
      ...summarize(row.course),
      progress: {
        courseId: row.course.id,
        enrollmentStatus: row.enrollment.status,
        completedLessonIds: [],
        totalLessons: row.course.lessonCount,
        percent: progressPercent(row.completedLessons, row.course.lessonCount),
      },
    }));
  }

  private async ownedCourse(userId: string, courseId: string): Promise<CourseRecord> {
    const course = await this.store.findCourse(courseId);
    if (course === null || course.ownerUserId !== userId) {
      throw new NotFoundException('error.lms.course_not_found');
    }
    return course;
  }

  private async progressFor(enrollment: EnrollmentRecord): Promise<Progress> {
    const lessons = await this.store.listLessons(enrollment.courseId);
    const done = new Set(await this.store.completedLessonIds(enrollment.id));
    const completedLessonIds = lessons.filter((l) => done.has(l.id)).map((l) => l.id);
    return {
      courseId: enrollment.courseId,
      enrollmentStatus: enrollment.status,
      completedLessonIds,
      totalLessons: lessons.length,
      percent: progressPercent(completedLessonIds.length, lessons.length),
    };
  }

  private content(lesson: LessonRecord, completed: boolean): LessonContent {
    return {
      ...toOutline(lesson),
      body: lesson.body,
      videoUrl: lesson.videoUrl,
      resourceUrl: lesson.resourceUrl,
      completed,
    };
  }
}
