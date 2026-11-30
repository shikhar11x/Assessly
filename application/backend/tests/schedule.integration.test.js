'use strict';

// Scheduling and instructions. Needs Postgres migrated through 006.
require('dotenv').config({ override: true, quiet: true });
process.env.NODE_ENV = 'test';

const request = require('supertest');
const { createApp } = require('../src/app');
const { pool } = require('../src/db');

const app = createApp();
const auth = (t) => ({ Authorization: `Bearer ${t}` });
const ids = [];
const users = [];
let teacherToken;

const mins = (n) => new Date(Date.now() + n * 60000).toISOString();

async function makeAssessment(extra) {
  const a = await request(app).post('/api/teacher/assessments').set(auth(teacherToken)).send({
    title: `Sched ${Date.now()}_${Math.random().toString(36).slice(2, 6)}`, durationMinutes: 30, questionsPerAttempt: 1,
    minAttendancePct: 0, instructions: 'No phones.', negativeMarking: 0.5, ...extra });
  expect(a.statusCode).toBe(201);
  ids.push(a.body.assessment.id);
  await request(app).post(`/api/teacher/assessments/${a.body.assessment.id}/questions`).set(auth(teacherToken))
    .send({ type: 'truefalse', prompt: 'Is it?', answer: true });
  await request(app).post(`/api/teacher/assessments/${a.body.assessment.id}/publish`).set(auth(teacherToken));
  return a.body.assessment;
}

async function student(assessmentId) {
  const email = `sc_${Date.now()}_${Math.random().toString(36).slice(2, 8)}@assessly.local`;
  const r = await request(app).post('/api/auth/register').send({ email, password: 'Test@12345', fullName: 'Sched' });
  users.push(r.body.user.id);
  await request(app).post(`/api/teacher/assessments/${assessmentId}/assign`).set(auth(teacherToken)).send({ studentIds: [r.body.user.id] });
  return r.body.token;
}

beforeAll(async () => {
  const l = await request(app).post('/api/auth/login').send({ email: 'teacher@assessly.local', password: 'Demo@12345' });
  teacherToken = l.body.token;
});

afterAll(async () => {
  await pool.query('DELETE FROM assessments WHERE id = ANY($1::uuid[])', [ids]);
  await pool.query('DELETE FROM users WHERE id = ANY($1::uuid[])', [users]);
  await pool.end();
});

describe('scheduling (integration)', () => {
  it('rejects an end time before the start time', async () => {
    const r = await request(app).post('/api/teacher/assessments').set(auth(teacherToken)).send({
      title: 'Bad window', durationMinutes: 10, questionsPerAttempt: 1, startsAt: mins(60), endsAt: mins(30) });
    expect(r.statusCode).toBe(400);
  });

  it('blocks starting before the window opens and after it closes', async () => {
    const future = await makeAssessment({ startsAt: mins(60), endsAt: mins(120) });
    const past = await makeAssessment({ startsAt: mins(-120), endsAt: mins(-60) });
    const t1 = await student(future.id);
    const t2 = await student(past.id);
    const early = await request(app).post(`/api/student/assessments/${future.id}/start`).set(auth(t1));
    const late = await request(app).post(`/api/student/assessments/${past.id}/start`).set(auth(t2));
    expect(early.statusCode).toBe(403);
    expect(early.body.error).toMatch(/opens at/);
    expect(late.statusCode).toBe(403);
    expect(late.body.error).toMatch(/closed/);
  });

  it('caps the attempt deadline at the end of the window', async () => {
    const a = await makeAssessment({ startsAt: mins(-5), endsAt: mins(10) });
    const token = await student(a.id);
    const s = await request(app).post(`/api/student/assessments/${a.id}/start`).set(auth(token));
    expect(s.statusCode).toBe(201);
    expect(s.body.attempt.remainingSeconds).toBeLessThanOrEqual(600);
    expect(s.body.attempt.remainingSeconds).toBeGreaterThan(500);
  });
});

describe('instructions endpoint (integration)', () => {
  it('shows rules and window state, and never leaks answers', async () => {
    const a = await makeAssessment({ startsAt: mins(60), endsAt: mins(120) });
    const token = await student(a.id);
    const d = await request(app).get(`/api/student/assessments/${a.id}`).set(auth(token));
    expect(d.statusCode).toBe(200);
    expect(d.body).toMatchObject({ instructions: 'No phones.', negativeMarking: 0.5, window: 'upcoming', questionTypes: ['truefalse'] });
    expect(JSON.stringify(d.body).toLowerCase()).not.toContain('correct');
    const list = await request(app).get('/api/student/assessments').set(auth(token));
    expect(list.body.assessments.find((x) => x.id === a.id).window).toBe('upcoming');
  });
});
