/**
 * LMS domain types. Money is integer poisha (src/common/money.ts).
 */

export type CourseStatus = 'draft' | 'published' | 'archived';
export type LessonKind = 'text' | 'video';
export type EnrollmentStatus = 'active' | 'completed' | 'cancelled';
export type CourseLevel = 'beginner' | 'intermediate' | 'advanced';

export interface CourseRecord {
  readonly id: string;
  readonly ownerUserId: string;
  readonly title: string;
  readonly summary: string | null;
  readonly category: string | null;
  readonly level: CourseLevel | null;
  readonly language: 'bn' | 'en';
  readonly pricePoisha: number;
  readonly status: CourseStatus;
  readonly publishedAt: Date | null;
  readonly lessonCount: number;
}

export interface LessonRecord {
  readonly id: string;
  readonly courseId: string;
  readonly position: number;
  readonly title: string;
  readonly kind: LessonKind;
  readonly body: string | null;
  readonly videoUrl: string | null;
  readonly resourceUrl: string | null;
  readonly durationMinutes: number | null;
  readonly isPreview: boolean;
}

export interface EnrollmentRecord {
  readonly id: string;
  readonly courseId: string;
  readonly userId: string;
  readonly status: EnrollmentStatus;
  readonly enrolledAt: Date;
  readonly completedAt: Date | null;
}

/** A lesson as listed in a course outline: content is never included. */
export interface LessonOutline {
  readonly id: string;
  readonly position: number;
  readonly title: string;
  readonly kind: LessonKind;
  readonly durationMinutes: number | null;
  readonly isPreview: boolean;
}

export function toOutline(lesson: LessonRecord): LessonOutline {
  return {
    id: lesson.id,
    position: lesson.position,
    title: lesson.title,
    kind: lesson.kind,
    durationMinutes: lesson.durationMinutes,
    isPreview: lesson.isPreview,
  };
}
