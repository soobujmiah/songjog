/**
 * Who may see what. Pure functions so every rule is unit-tested without a
 * database; the service calls these with records it loaded itself, never
 * with ids or roles taken from the request body.
 */

import { CourseRecord, EnrollmentRecord, LessonRecord } from './lms.types';

/** Draft and archived courses are visible only to their owner. */
export function canViewCourse(course: CourseRecord, userId: string | null): boolean {
  return course.status === 'published' || course.ownerUserId === userId;
}

/**
 * Lesson content: the owner always; anyone (signed in) for a preview lesson
 * of a published course; otherwise only an active or completed enrollment.
 */
export function canReadLesson(
  course: CourseRecord,
  lesson: LessonRecord,
  userId: string,
  enrollment: EnrollmentRecord | null,
): boolean {
  if (lesson.courseId !== course.id) return false;
  if (course.ownerUserId === userId) return true;
  if (course.status !== 'published') return false;
  if (lesson.isPreview) return true;
  return (
    enrollment !== null &&
    enrollment.userId === userId &&
    enrollment.status !== 'cancelled'
  );
}

export type EnrollDecision =
  | 'enroll'
  | 'already_enrolled'
  | 'not_found'
  | 'payment_required';

/**
 * Free published courses enroll immediately. Paid courses need a verified
 * payment, and no payment provider is wired yet, so they report
 * `payment_required` instead of pretending to charge.
 */
export function decideEnrollment(
  course: CourseRecord | null,
  existing: EnrollmentRecord | null,
): EnrollDecision {
  if (course === null || course.status !== 'published') return 'not_found';
  if (existing !== null && existing.status !== 'cancelled') return 'already_enrolled';
  if (course.pricePoisha > 0) return 'payment_required';
  return 'enroll';
}

export type PublishDecision = 'publish' | 'not_found' | 'needs_lessons' | 'archived';

export function decidePublish(
  course: CourseRecord | null,
  userId: string,
): PublishDecision {
  if (course === null || course.ownerUserId !== userId) return 'not_found';
  if (course.status === 'archived') return 'archived';
  if (course.lessonCount < 1) return 'needs_lessons';
  return 'publish';
}

/** Whole-percent progress, rounded down so 100 means truly complete. */
export function progressPercent(completedLessons: number, totalLessons: number): number {
  if (totalLessons <= 0) return 0;
  const bounded = Math.min(Math.max(completedLessons, 0), totalLessons);
  return Math.floor((bounded * 100) / totalLessons);
}
