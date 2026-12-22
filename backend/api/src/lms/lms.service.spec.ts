/**
 * LMS service tests (no database): ownership, publication, enrollment,
 * lesson access and progress rules.
 */

import { ConflictException, ForbiddenException, NotFoundException } from '@nestjs/common';

import { progressPercent } from './domain/access';
import { InMemoryLmsStore } from './in-memory-lms.store';
import { LmsService } from './lms.service';

const TEACHER = 'user-teacher';
const LEARNER = 'user-learner';
const STRANGER = 'user-stranger';

async function publishedCourse(service: LmsService, pricePoisha = 0) {
  const course = await service.createCourse(TEACHER, {
    title: '  হিসাববিজ্ঞান পরিচিতি ',
    category: 'accounting',
    pricePoisha,
  });
  const intro = await service.addLesson(TEACHER, course.id, {
    title: 'ভূমিকা',
    kind: 'text',
    body: 'প্রথম পাঠ',
    isPreview: true,
  });
  const second = await service.addLesson(TEACHER, course.id, {
    title: 'খতিয়ান',
    kind: 'video',
    videoUrl: 'https://videos.example/ledger',
    durationMinutes: 12,
  });
  await service.publish(TEACHER, course.id);
  return { course, intro, second };
}

describe('LmsService', () => {
  let service: LmsService;

  beforeEach(() => {
    service = new LmsService(new InMemoryLmsStore());
  });

  it('creates a draft course owned by the caller with a trimmed title', async () => {
    const course = await service.createCourse(TEACHER, { title: '  Excel basics  ' });
    expect(course).toMatchObject({
      title: 'Excel basics',
      status: 'draft',
      isOwner: true,
      isFree: true,
    });
    expect(await service.teaching(TEACHER)).toHaveLength(1);
    expect(await service.teaching(STRANGER)).toHaveLength(0);
  });

  it('hides draft courses from everyone except the owner', async () => {
    const course = await service.createCourse(TEACHER, { title: 'Draft' });
    await expect(service.courseDetail(course.id, null)).rejects.toThrow(
      NotFoundException,
    );
    await expect(service.courseDetail(course.id, STRANGER)).rejects.toThrow(
      NotFoundException,
    );
    expect((await service.courseDetail(course.id, TEACHER)).isOwner).toBe(true);
    expect(await service.catalog({})).toHaveLength(0);
  });

  it('only the owner can add lessons, and lessons are appended in order', async () => {
    const course = await service.createCourse(TEACHER, { title: 'Course' });
    await expect(
      service.addLesson(STRANGER, course.id, { title: 'x', kind: 'text', body: 'y' }),
    ).rejects.toThrow(NotFoundException);
    const a = await service.addLesson(TEACHER, course.id, {
      title: 'One',
      kind: 'text',
      body: 'b',
    });
    const b = await service.addLesson(TEACHER, course.id, {
      title: 'Two',
      kind: 'text',
      body: 'b',
    });
    expect([a.position, b.position]).toEqual([1, 2]);
  });

  it('rejects text lessons without a body and video lessons without https', async () => {
    const course = await service.createCourse(TEACHER, { title: 'Course' });
    await expect(
      service.addLesson(TEACHER, course.id, { title: 'x', kind: 'text', body: '   ' }),
    ).rejects.toThrow('error.lms.text_lesson_needs_body');
    await expect(
      service.addLesson(TEACHER, course.id, {
        title: 'x',
        kind: 'video',
        videoUrl: 'http://insecure.example/v',
      }),
    ).rejects.toThrow('error.lms.video_lesson_needs_https_url');
    await expect(
      service.addLesson(TEACHER, course.id, {
        title: 'x',
        kind: 'text',
        body: 'নোট',
        resourceUrl: 'http://drive.example/file',
      }),
    ).rejects.toThrow('error.lms.resource_needs_https_url');
  });

  it('serves a lesson file link only with the lesson content', async () => {
    const course = await service.createCourse(TEACHER, { title: 'Course' });
    const lesson = await service.addLesson(TEACHER, course.id, {
      title: 'নোট',
      kind: 'text',
      body: 'পড়ুন',
      resourceUrl: ' https://drive.google.com/file/d/abc/view ',
      isPreview: true,
    });
    expect(lesson).not.toHaveProperty('resourceUrl');
    await service.publish(TEACHER, course.id);
    const content = await service.lesson(STRANGER, course.id, lesson.id);
    expect(content.resourceUrl).toBe('https://drive.google.com/file/d/abc/view');
  });

  it('cannot publish a course without lessons, or someone else’s course', async () => {
    const course = await service.createCourse(TEACHER, { title: 'Empty' });
    await expect(service.publish(TEACHER, course.id)).rejects.toThrow(ConflictException);
    await expect(service.publish(STRANGER, course.id)).rejects.toThrow(NotFoundException);
  });

  it('publishes into the public catalogue with an outline but no lesson content', async () => {
    const { course } = await publishedCourse(service);
    const catalog = await service.catalog({ search: 'হিসাব' });
    expect(catalog.map((c) => c.id)).toEqual([course.id]);
    const detail = await service.courseDetail(course.id, null);
    expect(detail.status).toBe('published');
    expect(detail.lessons).toHaveLength(2);
    expect(detail.lessons[0]).not.toHaveProperty('body');
    expect(detail.lessons[1]).not.toHaveProperty('videoUrl');
  });

  it('locks the price once published', async () => {
    const { course } = await publishedCourse(service);
    await expect(
      service.updateCourse(TEACHER, course.id, { pricePoisha: 50000 }),
    ).rejects.toThrow('error.lms.price_locked_after_publish');
    const updated = await service.updateCourse(TEACHER, course.id, { summary: 'নতুন' });
    expect(updated.summary).toBe('নতুন');
  });

  it('preview lessons are open; other lessons need enrollment', async () => {
    const { course, intro, second } = await publishedCourse(service);
    expect((await service.lesson(LEARNER, course.id, intro.id)).body).toBe('প্রথম পাঠ');
    await expect(service.lesson(LEARNER, course.id, second.id)).rejects.toThrow(
      ForbiddenException,
    );
    expect((await service.lesson(TEACHER, course.id, second.id)).videoUrl).toContain(
      'https://',
    );
  });

  it('enrolls free courses, is idempotent, and tracks progress to completion', async () => {
    const { course, intro, second } = await publishedCourse(service);
    const first = await service.enroll(LEARNER, course.id);
    expect(first.status).toBe('enrolled');
    expect((await service.enroll(LEARNER, course.id)).status).toBe('already_enrolled');

    let progress = await service.completeLesson(LEARNER, course.id, intro.id);
    expect(progress).toMatchObject({ percent: 50, enrollmentStatus: 'active' });
    progress = await service.completeLesson(LEARNER, course.id, intro.id);
    expect(progress.percent).toBe(50);

    expect((await service.lesson(LEARNER, course.id, second.id)).completed).toBe(false);
    progress = await service.completeLesson(LEARNER, course.id, second.id);
    expect(progress).toMatchObject({ percent: 100, enrollmentStatus: 'completed' });

    const learning = await service.learning(LEARNER);
    expect(learning).toHaveLength(1);
    expect(learning[0].progress.percent).toBe(100);
  });

  it('reports payment_required for paid courses instead of enrolling', async () => {
    const { course } = await publishedCourse(service, 150000);
    expect(await service.enroll(LEARNER, course.id)).toEqual({
      status: 'payment_required',
      pricePoisha: 150000,
    });
    await expect(service.progress(LEARNER, course.id)).rejects.toThrow(NotFoundException);
  });

  it('progress cannot be recorded without enrollment', async () => {
    const { course, intro } = await publishedCourse(service);
    await expect(service.completeLesson(STRANGER, course.id, intro.id)).rejects.toThrow(
      ForbiddenException,
    );
  });

  it('archived courses leave the catalogue and refuse enrollment', async () => {
    const { course } = await publishedCourse(service);
    await service.archive(TEACHER, course.id);
    expect(await service.catalog({})).toHaveLength(0);
    await expect(service.enroll(LEARNER, course.id)).rejects.toThrow(NotFoundException);
  });
});

describe('progressPercent', () => {
  it('rounds down and bounds the result', () => {
    expect(progressPercent(0, 0)).toBe(0);
    expect(progressPercent(1, 3)).toBe(33);
    expect(progressPercent(2, 3)).toBe(66);
    expect(progressPercent(3, 3)).toBe(100);
    expect(progressPercent(5, 3)).toBe(100);
  });
});
