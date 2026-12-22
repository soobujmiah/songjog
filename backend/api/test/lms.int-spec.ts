/**
 * LMS — INTEGRATION test against real PostgreSQL (migration 003).
 *
 * Proves the repository SQL, the append-position transaction, enrollment
 * upsert, idempotent progress and automatic completion against the real
 * schema, plus the schema CHECKs as the last line of defence.
 *
 * Skips itself when DATABASE_URL is absent. CI always provides one.
 */

import { randomInt } from 'node:crypto';

import { Pool } from 'pg';

import { PgUnitOfWork } from '../src/common/database/pg-unit-of-work';
import { LmsRepository } from '../src/lms/lms.repository';
import { LmsService } from '../src/lms/lms.service';

const DATABASE_URL = process.env.DATABASE_URL;
const describeIfDb = DATABASE_URL ? describe : describe.skip;

describeIfDb('LMS against real PostgreSQL', () => {
  let pool: Pool;
  let service: LmsService;
  const users: string[] = [];
  const courses: string[] = [];

  async function newUser(): Promise<string> {
    const phone = `+88017${String(randomInt(0, 99_999_999)).padStart(8, '0')}`;
    const result = await pool.query<{ id: string }>(
      `INSERT INTO app_user (phone_e164) VALUES ($1) RETURNING id`,
      [phone],
    );
    users.push(result.rows[0].id);
    return result.rows[0].id;
  }

  beforeAll(async () => {
    pool = new Pool({ connectionString: DATABASE_URL });
    service = new LmsService(new LmsRepository(pool, new PgUnitOfWork(pool)));
  });

  afterAll(async () => {
    if (courses.length > 0) {
      await pool.query(
        `DELETE FROM lesson_progress WHERE enrollment_id IN
           (SELECT id FROM enrollment WHERE course_id = ANY($1::uuid[]))`,
        [courses],
      );
      await pool.query(`DELETE FROM enrollment WHERE course_id = ANY($1::uuid[])`, [courses]);
      await pool.query(`DELETE FROM lesson WHERE course_id = ANY($1::uuid[])`, [courses]);
      await pool.query(`DELETE FROM course WHERE id = ANY($1::uuid[])`, [courses]);
    }
    if (users.length > 0) {
      await pool.query(`DELETE FROM app_user WHERE id = ANY($1::uuid[])`, [users]);
    }
    await pool?.end();
  });

  it('runs the full course lifecycle', async () => {
    const teacher = await newUser();
    const learner = await newUser();

    const course = await service.createCourse(teacher, {
      title: 'ডিজিটাল হিসাব রাখা',
      category: 'business',
      level: 'beginner',
    });
    courses.push(course.id);

    const [one, two, three] = await Promise.all([
      service.addLesson(teacher, course.id, { title: 'এক', kind: 'text', body: 'পাঠ ১' }),
      service.addLesson(teacher, course.id, { title: 'দুই', kind: 'text', body: 'পাঠ ২' }),
      service.addLesson(teacher, course.id, {
        title: 'তিন',
        kind: 'video',
        videoUrl: 'https://videos.example/three',
        resourceUrl: 'https://drive.example/notes.pdf',
        isPreview: true,
      }),
    ]);
    // Concurrent appends still get distinct, gapless positions.
    expect([one, two, three].map((l) => l.position).sort()).toEqual([1, 2, 3]);

    await service.publish(teacher, course.id);
    const catalog = await service.catalog({ search: 'হিসাব' });
    expect(catalog.map((c) => c.id)).toContain(course.id);

    // The preview lesson's file link round-trips through migration 007.
    const preview = await service.lesson(learner, course.id, three.id);
    expect(preview.resourceUrl).toBe('https://drive.example/notes.pdf');

    expect((await service.enroll(learner, course.id)).status).toBe('enrolled');
    expect((await service.enroll(learner, course.id)).status).toBe('already_enrolled');

    const lessons = (await service.courseDetail(course.id, learner)).lessons;
    for (const lesson of lessons.slice(0, 2)) {
      await service.completeLesson(learner, course.id, lesson.id);
      await service.completeLesson(learner, course.id, lesson.id);
    }
    expect((await service.progress(learner, course.id)).percent).toBe(66);

    const final = await service.completeLesson(learner, course.id, lessons[2].id);
    expect(final).toMatchObject({ percent: 100, enrollmentStatus: 'completed' });

    const learning = await service.learning(learner);
    expect(learning.find((c) => c.id === course.id)?.progress.percent).toBe(100);
    expect((await service.teaching(teacher)).map((c) => c.id)).toContain(course.id);
  });

  it('keeps draft and paid courses honest', async () => {
    const teacher = await newUser();
    const learner = await newUser();
    const paid = await service.createCourse(teacher, { title: 'Paid', pricePoisha: 99900 });
    courses.push(paid.id);
    await service.addLesson(teacher, paid.id, { title: 'x', kind: 'text', body: 'y' });

    await expect(service.enroll(learner, paid.id)).rejects.toThrow('course_not_found');
    await service.publish(teacher, paid.id);
    expect(await service.enroll(learner, paid.id)).toEqual({
      status: 'payment_required',
      pricePoisha: 99900,
    });
  });

  it('schema rejects a published course without a timestamp and an http video', async () => {
    const teacher = await newUser();
    await expect(
      pool.query(
        `INSERT INTO course (owner_user_id, title, status) VALUES ($1, 'Bad', 'published')`,
        [teacher],
      ),
    ).rejects.toThrow(/course_published_has_timestamp/);

    const draft = await service.createCourse(teacher, { title: 'Draft' });
    courses.push(draft.id);
    await expect(
      pool.query(
        `INSERT INTO lesson (course_id, position, title, kind, video_url)
         VALUES ($1, 1, 'v', 'video', 'http://insecure.example')`,
        [draft.id],
      ),
    ).rejects.toThrow(/video_url/);
  });
});
