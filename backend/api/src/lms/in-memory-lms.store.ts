/**
 * In-memory LmsStore for unit tests. Mirrors the PostgreSQL semantics that
 * matter to the service: append positions, unique enrollment per learner,
 * idempotent progress and completion when every lesson is done.
 */

import {
  CourseRecord,
  CourseStatus,
  EnrollmentRecord,
  LessonRecord,
} from './domain/lms.types';
import {
  CatalogQuery,
  CourseChanges,
  LearningRow,
  LmsStore,
  NewCourse,
  NewLesson,
} from './lms.store';

export class InMemoryLmsStore implements LmsStore {
  private courses = new Map<string, Omit<CourseRecord, 'lessonCount'>>();
  private lessons: LessonRecord[] = [];
  private enrollments: EnrollmentRecord[] = [];
  private progress = new Map<string, Set<string>>();
  private seq = 0;

  private id(prefix: string): string {
    this.seq += 1;
    return `${prefix}-${this.seq}`;
  }

  private withCount(course: Omit<CourseRecord, 'lessonCount'>): CourseRecord {
    const lessonCount = this.lessons.filter((l) => l.courseId === course.id).length;
    return { ...course, lessonCount };
  }

  async listPublished(query: CatalogQuery): Promise<CourseRecord[]> {
    const search = query.search?.toLowerCase();
    return [...this.courses.values()]
      .filter((c) => c.status === 'published')
      .filter((c) => !query.category || c.category === query.category)
      .filter(
        (c) =>
          !search ||
          c.title.toLowerCase().includes(search) ||
          (c.summary ?? '').toLowerCase().includes(search),
      )
      .slice(query.offset, query.offset + query.limit)
      .map((c) => this.withCount(c));
  }

  async findCourse(courseId: string): Promise<CourseRecord | null> {
    const course = this.courses.get(courseId);
    return course ? this.withCount(course) : null;
  }

  async listOwned(userId: string): Promise<CourseRecord[]> {
    return [...this.courses.values()]
      .filter((c) => c.ownerUserId === userId)
      .map((c) => this.withCount(c));
  }

  async insertCourse(course: NewCourse): Promise<CourseRecord> {
    const record = {
      ...course,
      id: this.id('course'),
      status: 'draft' as CourseStatus,
      publishedAt: null,
    };
    this.courses.set(record.id, record);
    return this.withCount(record);
  }

  async updateCourse(courseId: string, changes: CourseChanges): Promise<CourseRecord> {
    const current = this.courses.get(courseId)!;
    const defined = Object.fromEntries(
      Object.entries(changes).filter(([, value]) => value !== undefined),
    );
    const next = { ...current, ...defined };
    this.courses.set(courseId, next);
    return this.withCount(next);
  }

  async setCourseStatus(courseId: string, status: CourseStatus): Promise<CourseRecord> {
    const current = this.courses.get(courseId)!;
    const publishedAt =
      status === 'published' ? (current.publishedAt ?? new Date()) : current.publishedAt;
    const next = { ...current, status, publishedAt };
    this.courses.set(courseId, next);
    return this.withCount(next);
  }

  async listLessons(courseId: string): Promise<LessonRecord[]> {
    return this.lessons
      .filter((l) => l.courseId === courseId)
      .sort((a, b) => a.position - b.position);
  }

  async findLesson(courseId: string, lessonId: string): Promise<LessonRecord | null> {
    return this.lessons.find((l) => l.courseId === courseId && l.id === lessonId) ?? null;
  }

  async appendLesson(courseId: string, lesson: NewLesson): Promise<LessonRecord> {
    const position = (await this.listLessons(courseId)).length + 1;
    const record: LessonRecord = { ...lesson, id: this.id('lesson'), courseId, position };
    this.lessons.push(record);
    return record;
  }

  async findEnrollment(
    courseId: string,
    userId: string,
  ): Promise<EnrollmentRecord | null> {
    const match = (e: EnrollmentRecord) => e.courseId === courseId && e.userId === userId;
    return this.enrollments.find(match) ?? null;
  }

  async upsertActiveEnrollment(
    courseId: string,
    userId: string,
  ): Promise<EnrollmentRecord> {
    const existing = await this.findEnrollment(courseId, userId);
    if (existing && existing.status !== 'cancelled') return existing;
    const record: EnrollmentRecord = {
      id: existing?.id ?? this.id('enrollment'),
      courseId,
      userId,
      status: 'active',
      enrolledAt: new Date(),
      completedAt: null,
    };
    this.enrollments = this.enrollments.filter((e) => e.id !== record.id).concat(record);
    return record;
  }

  async listLearning(userId: string): Promise<LearningRow[]> {
    return this.enrollments
      .filter((e) => e.userId === userId && e.status !== 'cancelled')
      .map((enrollment) => ({
        enrollment,
        course: this.withCount(this.courses.get(enrollment.courseId)!),
        completedLessons: this.progress.get(enrollment.id)?.size ?? 0,
      }));
  }

  async completedLessonIds(enrollmentId: string): Promise<string[]> {
    return [...(this.progress.get(enrollmentId) ?? new Set<string>())];
  }

  async completeLesson(
    enrollment: EnrollmentRecord,
    lessonId: string,
  ): Promise<EnrollmentRecord> {
    const done = this.progress.get(enrollment.id) ?? new Set<string>();
    done.add(lessonId);
    this.progress.set(enrollment.id, done);
    const total = (await this.listLessons(enrollment.courseId)).length;
    const current = this.enrollments.find((e) => e.id === enrollment.id)!;
    if (current.status === 'active' && total > 0 && done.size === total) {
      const completed: EnrollmentRecord = {
        ...current,
        status: 'completed',
        completedAt: new Date(),
      };
      const replace = (e: EnrollmentRecord) => (e.id === current.id ? completed : e);
      this.enrollments = this.enrollments.map(replace);
      return completed;
    }
    return current;
  }
}
