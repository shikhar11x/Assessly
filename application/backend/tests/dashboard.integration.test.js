'use strict';

// Teacher dashboard numbers. Needs Postgres migrated through 007.
require('dotenv').config({ override: true, quiet: true });
process.env.NODE_ENV = 'test';

const request = require('supertest');
const { createApp } = require('../src/app');
const { pool } = require('../src/db');

const app = createApp();
const auth = (t) => ({ Authorization: `Bearer ${t}` });
const stamp = Date.now();
const topic = `ZTopic${stamp}`;
const users = [];
let teacherToken;
let assessmentId;

beforeAll(async () => {
  const l = await request(app).post('/api/auth/login').send({ email: 'teacher@assessly.local', password: 'Demo@12345' });
  teacherToken = l.body.token;
  const a = await request(app).post('/api/teacher/assessments').set(auth(teacherToken)).send({
    title: `Dash ${stamp}`, durationMinutes: 10, questionsPerAttempt: 1, minAttendancePct: 0 });
  assessmentId = a.body.assessment.id;
  const q = await request(app).post(`/api/teacher/assessments/${assessmentId}/questions`).set(auth(teacherToken))
    .send({ type: 'truefalse', prompt: 'Topic question', answer: true, topic });
  expect(q.statusCode).toBe(201);
  expect((await request(app).post(`/api/teacher/assessments/${assessmentId}/publish`).set(auth(teacherToken))).statusCode).toBe(200);
});

afterAll(async () => {
  await pool.query('DELETE FROM assessments WHERE id = $1', [assessmentId]);
  await pool.query('DELETE FROM users WHERE id = ANY($1::uuid[])', [users]);
  await pool.end();
});

describe('teacher dashboard (integration)', () => {
  it('rejects students', async () => {
    const r = await request(app).post('/api/auth/register')
      .send({ email: `dsh_s_${stamp}@assessly.local`, password: 'Test@12345', fullName: 'Dash Student' });
    users.push(r.body.user.id);
    expect((await request(app).get('/api/teacher/dashboard').set(auth(r.body.token))).statusCode).toBe(403);
  });

  it('shows submissions, trend and weak topics after a student answers correctly', async () => {
    const r = await request(app).post('/api/auth/register')
      .send({ email: `dsh_a_${stamp}@assessly.local`, password: 'Test@12345', fullName: 'Dash Answerer' });
    users.push(r.body.user.id);
    await request(app).post(`/api/teacher/assessments/${assessmentId}/assign`).set(auth(teacherToken)).send({ studentIds: [r.body.user.id] });
    const st = await request(app).post(`/api/student/assessments/${assessmentId}/start`).set(auth(r.body.token));
    const attemptId = st.body.attempt.id;
    await request(app).put(`/api/student/attempts/${attemptId}/answers/${st.body.questions[0].id}`)
      .set(auth(r.body.token)).send({ selectedOption: 0 });
    await request(app).post(`/api/student/attempts/${attemptId}/submit`).set(auth(r.body.token));

    const d = await request(app).get('/api/teacher/dashboard').set(auth(teacherToken));
    expect(d.statusCode).toBe(200);
    expect(d.body.stats.submissions).toBeGreaterThanOrEqual(1);
    expect(d.body.stats.assessments).toBeGreaterThanOrEqual(1);
    const t = d.body.trend.find((x) => x.assessmentId === assessmentId);
    expect(t.avgPct).toBe(100);
    const w = d.body.weakTopics.find((x) => x.topic === topic);
    expect(w).toMatchObject({ answered: 1, correct: 1, accuracyPct: 100 });
    expect(Array.isArray(d.body.classes)).toBe(true);
  });

  it('filters by class and validates the class id', async () => {
    const none = await request(app).get('/api/teacher/dashboard?batchId=00000000-0000-0000-0000-000000000000').set(auth(teacherToken));
    expect(none.statusCode).toBe(200);
    expect(none.body.stats).toMatchObject({ students: 0, submissions: 0 });
    expect((await request(app).get('/api/teacher/dashboard?batchId=abc').set(auth(teacherToken))).statusCode).toBe(400);
  });

  it('lists classes and their students', async () => {
    const c = await request(app).get('/api/teacher/classes').set(auth(teacherToken));
    expect(c.statusCode).toBe(200);
    if (c.body.classes.length) {
      const s = await request(app).get(`/api/teacher/classes/${c.body.classes[0].id}/students`).set(auth(teacherToken));
      expect(s.statusCode).toBe(200);
      expect(Array.isArray(s.body.students)).toBe(true);
    }
  });
});
