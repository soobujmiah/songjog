/**
 * LMS persistence boundary. `LmsRepository` is the PostgreSQL implementation;
 * unit tests use an in-memory implementation of the same interface.
 */

import {
  CourseLevel,
  CourseRecord,
  CourseStatus,
  EnrollmentRecord,
  LessonKind,
  LessonRecord,
} from './domain/lms.types';

export const LMS_STORE = Symbol('LMS_STORE');

export interface NewCourse {
  readonly ownerUserId: string;
  readonly title: string;
  readonly summary: string | null;
  readonly category: string | null;
  readonly level: CourseLevel | null;
  readonly language: 'bn' | 'en';
  readonly pricePoisha: number;
}

export interface CourseChanges {
  readonly title?: string;
  readonly summary?: string | null;
  readonly category?: string | null;
  readonly level?: CourseLevel | null;
  readonly pricePoisha?: number;
}

export interface NewLesson {
  readonly title: string;
  readonly kind: LessonKind;
  readonly body: string | null;
  readonly videoUrl: string | null;
  readonly resourceUrl: string | null;
  readonly durationMinutes: number | null;
  readonly isPreview: boolean;
}

export interface CatalogQuery {
  readonly search?: string;
  readonly category?: string;
  readonly limit: number;
  readonly offset: number;
}

export interface LearningRow {
  readonly enrollment: EnrollmentRecord;
  readonly course: CourseRecord;
  readonly completedLessons: number;
}

export interface LmsStore {
  listPublished(query: CatalogQuery): Promise<CourseRecord[]>;
  findCourse(courseId: string): Promise<CourseRecord | null>;
  listOwned(userId: string): Promise<CourseRecord[]>;
  insertCourse(course: NewCourse): Promise<CourseRecord>;
  updateCourse(courseId: string, changes: CourseChanges): Promise<CourseRecord>;
  setCourseStatus(courseId: string, status: CourseStatus): Promise<CourseRecord>;

  listLessons(courseId: string): Promise<LessonRecord[]>;
  findLesson(courseId: string, lessonId: string): Promise<LessonRecord | null>;
  /** Appends at the next position. */
  appendLesson(courseId: string, lesson: NewLesson): Promise<LessonRecord>;

  findEnrollment(courseId: string, userId: string): Promise<EnrollmentRecord | null>;
  /** Creates, or reactivates a cancelled enrollment. */
  upsertActiveEnrollment(courseId: string, userId: string): Promise<EnrollmentRecord>;
  listLearning(userId: string): Promise<LearningRow[]>;
  completedLessonIds(enrollmentId: string): Promise<string[]>;
  /**
   * Records a completed lesson (idempotent) and, when every lesson of the
   * course is complete, marks the enrollment completed. Returns the
   * enrollment as it stands afterwards.
   */
  completeLesson(
    enrollment: EnrollmentRecord,
    lessonId: string,
  ): Promise<EnrollmentRecord>;
}
