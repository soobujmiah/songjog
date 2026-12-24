/**
 * LMS repository (PostgreSQL). Owns `course`, `lesson`, `enrollment` and
 * `lesson_progress` (migration 003). All parameters are bound.
 */

import { Inject, Injectable } from '@nestjs/common';
import { Pool } from 'pg';

import { PG_POOL } from '../common/database/pg.provider';
import { UNIT_OF_WORK, UnitOfWork } from '../common/database/unit-of-work';

import {
  CourseLevel,
  CourseRecord,
  CourseStatus,
  EnrollmentRecord,
  EnrollmentStatus,
  LessonKind,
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

interface CourseRow {
  id: string;
  owner_user_id: string;
  title: string;
  summary: string | null;
  category: string | null;
  level: string | null;
  language: 'bn' | 'en';
  price_poisha: string;
  status: CourseStatus;
  published_at: Date | null;
  lesson_count: string;
}

interface LessonRow {
  id: string;
  course_id: string;
  position: number;
  title: string;
  kind: LessonKind;
  body: string | null;
  video_url: string | null;
  resource_url: string | null;
  duration_minutes: number | null;
  is_preview: boolean;
}

interface EnrollmentRow {
  id: string;
  course_id: string;
  user_id: string;
  status: EnrollmentStatus;
  enrolled_at: Date;
  completed_at: Date | null;
}

const COURSE_COLUMNS = `
  c.id, c.owner_user_id, c.title, c.summary, c.category, c.level, c.language,
  c.price_poisha, c.status, c.published_at,
  (SELECT count(*) FROM lesson l WHERE l.course_id = c.id) AS lesson_count`;

function toCourse(row: CourseRow): CourseRecord {
  return {
    id: row.id,
    ownerUserId: row.owner_user_id,
    title: row.title,
    summary: row.summary,
    category: row.category,
    level: row.level as CourseLevel | null,
    language: row.language,
    // BIGINT arrives as a string; prices are far below 2^53.
    pricePoisha: Number(row.price_poisha),
    status: row.status,
    publishedAt: row.published_at,
    lessonCount: Number(row.lesson_count),
  };
}

function toLesson(row: LessonRow): LessonRecord {
  return {
    id: row.id,
    courseId: row.course_id,
    position: row.position,
    title: row.title,
    kind: row.kind,
    body: row.body,
    videoUrl: row.video_url,
    resourceUrl: row.resource_url,
    durationMinutes: row.duration_minutes,
    isPreview: row.is_preview,
  };
}

function toEnrollment(row: EnrollmentRow): EnrollmentRecord {
  return {
    id: row.id,
    courseId: row.course_id,
    userId: row.user_id,
    status: row.status,
    enrolledAt: row.enrolled_at,
    completedAt: row.completed_at,
  };
}

@Injectable()
export class LmsRepository implements LmsStore {
  constructor(
    @Inject(PG_POOL) private readonly pool: Pool,
    @Inject(UNIT_OF_WORK) private readonly uow: UnitOfWork,
  ) {}

  async listPublished(query: CatalogQuery): Promise<CourseRecord[]> {
    const params: unknown[] = [];
    const where = [`c.status = 'published'`];
    if (query.search) {
      params.push(`%${query.search.replace(/[\\%_]/g, (m) => `\\${m}`)}%`);
      const n = params.length;
      where.push(`(c.title ILIKE $${n} OR c.summary ILIKE $${n})`);
    }
    if (query.category) {
      params.push(query.category);
      where.push(`c.category = $${params.length}`);
    }
    params.push(query.limit, query.offset);
    const result = await this.pool.query<CourseRow>(
      `SELECT ${COURSE_COLUMNS} FROM course c
        WHERE ${where.join(' AND ')}
        ORDER BY c.published_at DESC, c.id
        LIMIT $${params.length - 1} OFFSET $${params.length}`,
      params,
    );
    return result.rows.map(toCourse);
  }

  async findCourse(courseId: string): Promise<CourseRecord | null> {
    const result = await this.pool.query<CourseRow>(
      `SELECT ${COURSE_COLUMNS} FROM course c WHERE c.id = $1`,
      [courseId],
    );
    return result.rows[0] ? toCourse(result.rows[0]) : null;
  }

  async listOwned(userId: string): Promise<CourseRecord[]> {
    const result = await this.pool.query<CourseRow>(
      `SELECT ${COURSE_COLUMNS} FROM course c
        WHERE c.owner_user_id = $1 ORDER BY c.created_at DESC`,
      [userId],
    );
    return result.rows.map(toCourse);
  }

  async insertCourse(course: NewCourse): Promise<CourseRecord> {
    const result = await this.pool.query<{ id: string }>(
      `INSERT INTO course (owner_user_id, title, summary, category, level, language, price_poisha)
       VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING id`,
      [
        course.ownerUserId,
        course.title,
        course.summary,
        course.category,
        course.level,
        course.language,
        course.pricePoisha,
      ],
    );
    return (await this.findCourse(result.rows[0].id))!;
  }

  async updateCourse(courseId: string, changes: CourseChanges): Promise<CourseRecord> {
    const sets: string[] = [];
    const params: unknown[] = [];
    const add = (column: string, value: unknown) => {
      params.push(value);
      sets.push(`${column} = $${params.length}`);
    };
    if (changes.title !== undefined) add('title', changes.title);
    if (changes.summary !== undefined) add('summary', changes.summary);
    if (changes.category !== undefined) add('category', changes.category);
    if (changes.level !== undefined) add('level', changes.level);
    if (changes.pricePoisha !== undefined) add('price_poisha', changes.pricePoisha);
    if (sets.length > 0) {
      params.push(courseId);
      await this.pool.query(
        `UPDATE course SET ${sets.join(', ')}, updated_at = now()
          WHERE id = $${params.length}`,
        params,
      );
    }
    return (await this.findCourse(courseId))!;
  }

  async setCourseStatus(courseId: string, status: CourseStatus): Promise<CourseRecord> {
    await this.pool.query(
      `UPDATE course
          SET status = $2::course_status,
              published_at = CASE WHEN $2::course_status = 'published'
                                  THEN COALESCE(published_at, now())
                                  ELSE published_at END,
              updated_at = now()
        WHERE id = $1`,
      [courseId, status],
    );
    return (await this.findCourse(courseId))!;
  }

  async listLessons(courseId: string): Promise<LessonRecord[]> {
    const result = await this.pool.query<LessonRow>(
      `SELECT * FROM lesson WHERE course_id = $1 ORDER BY position`,
      [courseId],
    );
    return result.rows.map(toLesson);
  }

  async findLesson(courseId: string, lessonId: string): Promise<LessonRecord | null> {
    const result = await this.pool.query<LessonRow>(
      `SELECT * FROM lesson WHERE course_id = $1 AND id = $2`,
      [courseId, lessonId],
    );
    return result.rows[0] ? toLesson(result.rows[0]) : null;
  }

  async appendLesson(courseId: string, lesson: NewLesson): Promise<LessonRecord> {
    return this.uow.withTransaction(async (tx) => {
      // Lock the course row so two concurrent appends cannot pick the same
      // position; the UNIQUE constraint remains the last line of defence.
      await tx.query(`SELECT id FROM course WHERE id = $1 FOR UPDATE`, [courseId]);
      const rows = await tx.query<LessonRow>(
        `INSERT INTO lesson (course_id, position, title, kind, body, video_url, duration_minutes, is_preview, resource_url)
         VALUES ($1, (SELECT COALESCE(MAX(position), 0) + 1 FROM lesson WHERE course_id = $1),
                 $2, $3, $4, $5, $6, $7, $8)
         RETURNING *`,
        [
          courseId,
          lesson.title,
          lesson.kind,
          lesson.body,
          lesson.videoUrl,
          lesson.durationMinutes,
          lesson.isPreview,
          lesson.resourceUrl,
        ],
      );
      await tx.query(`UPDATE course SET updated_at = now() WHERE id = $1`, [courseId]);
      return toLesson(rows[0]);
    });
  }

  async findEnrollment(
    courseId: string,
    userId: string,
  ): Promise<EnrollmentRecord | null> {
    const result = await this.pool.query<EnrollmentRow>(
      `SELECT * FROM enrollment WHERE course_id = $1 AND user_id = $2`,
      [courseId, userId],
    );
    return result.rows[0] ? toEnrollment(result.rows[0]) : null;
  }

  async upsertActiveEnrollment(
    courseId: string,
    userId: string,
  ): Promise<EnrollmentRecord> {
    const result = await this.pool.query<EnrollmentRow>(
      `INSERT INTO enrollment (course_id, user_id) VALUES ($1, $2)
       ON CONFLICT (course_id, user_id)
       DO UPDATE SET status = 'active', enrolled_at = now(), completed_at = NULL
             WHERE enrollment.status = 'cancelled'
       RETURNING *`,
      [courseId, userId],
    );
    if (result.rows[0]) return toEnrollment(result.rows[0]);
    // Conflict with an already active/completed enrollment: return it as is.
    return (await this.findEnrollment(courseId, userId))!;
  }

  async listLearning(userId: string): Promise<LearningRow[]> {
    const result = await this.pool.query<
      EnrollmentRow & { completed_lessons: string; course_json: CourseRow }
    >(
      `SELECT e.*,
              (SELECT count(*) FROM lesson_progress p WHERE p.enrollment_id = e.id) AS completed_lessons,
              (SELECT row_to_json(x) FROM (SELECT ${COURSE_COLUMNS} FROM course c WHERE c.id = e.course_id) x) AS course_json
         FROM enrollment e
        WHERE e.user_id = $1 AND e.status <> 'cancelled'
        ORDER BY e.enrolled_at DESC`,
      [userId],
    );
    return result.rows.map((row) => ({
      enrollment: toEnrollment(row),
      course: toCourse({
        ...row.course_json,
        published_at: row.course_json.published_at
          ? new Date(row.course_json.published_at)
          : null,
      }),
      completedLessons: Number(row.completed_lessons),
    }));
  }

  async completedLessonIds(enrollmentId: string): Promise<string[]> {
    const result = await this.pool.query<{ lesson_id: string }>(
      `SELECT lesson_id FROM lesson_progress WHERE enrollment_id = $1`,
      [enrollmentId],
    );
    return result.rows.map((r) => r.lesson_id);
  }

  async completeLesson(
    enrollment: EnrollmentRecord,
    lessonId: string,
  ): Promise<EnrollmentRecord> {
    return this.uow.withTransaction(async (tx) => {
      await tx.query(
        `INSERT INTO lesson_progress (enrollment_id, lesson_id) VALUES ($1, $2)
         ON CONFLICT (enrollment_id, lesson_id) DO NOTHING`,
        [enrollment.id, lessonId],
      );
      const rows = await tx.query<EnrollmentRow>(
        `UPDATE enrollment e
            SET status = 'completed', completed_at = now()
          WHERE e.id = $1
            AND e.status = 'active'
            AND (SELECT count(*) FROM lesson l WHERE l.course_id = e.course_id) > 0
            AND (SELECT count(*) FROM lesson l WHERE l.course_id = e.course_id)
                = (SELECT count(*) FROM lesson_progress p WHERE p.enrollment_id = e.id)
          RETURNING e.*`,
        [enrollment.id],
      );
      if (rows[0]) return toEnrollment(rows[0]);
      const current = await tx.query<EnrollmentRow>(
        `SELECT * FROM enrollment WHERE id = $1`,
        [enrollment.id],
      );
      return toEnrollment(current[0]);
    });
  }
}
