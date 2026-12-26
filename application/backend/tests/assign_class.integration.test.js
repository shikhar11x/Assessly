'use strict';

// Teacher assigns a whole class to an assessment. Needs Postgres migrated and demo users seeded.
require('dotenv').config({ override: true, quiet: true });
process.env.NODE_ENV = 'test';

const request = require('supertest');
const { createApp } = require('../src/app');
const { pool } = require('../src/db');

const app = createApp();
const auth = (t) => ({ Authorization: `Bearer ${t}` });
const stamp = Date.now();
const users = [];
let deptId;
let assessmentId;
let teacherToken;
let adminToken;
let batchId;

beforeAll(async () => {
  const t = await request(app).post('/api/auth/login').send({ email: 'teacher@assessly.local', password: 'Demo@12345' });
  const a = await request(app).post('/api/auth/login').send({ email: 'admin@assessly.local', password: 'Demo@12345' });
  teacherToken = t.body.token;
  adminToken = a.body.token;
});

afterAll(async () => {
  if (assessmentId) await pool.query('DELETE FROM assessments WHERE id = $1', [assessmentId]);
  if (deptId) await pool.query('DELETE FROM departments WHERE id = $1', [deptId]);
  await pool.query('DELETE FROM users WHERE id = ANY($1::uuid[])', [users]);
  await pool.end();
});

describe('assign a class (integration)', () => {
  it('assigns every student of the class once and rejects bad input', async () => {
    const d = await request(app).post('/api/admin/departments').set(auth(adminToken)).send({ name: `AC ${stamp}`, code: `ac${stamp}`.slice(0, 12) });
    deptId = d.body.department.id;
    const c = await request(app).post('/api/admin/courses').set(auth(adminToken)).send({ departmentId: deptId, name: 'C', code: 'ac1', semester: 1 });
    const b = await request(app).post('/api/admin/batches').set(auth(adminToken)).send({ courseId: c.body.id, name: 'AC batch', section: 'A', year: 2026 });
    batchId = b.body.id;
    const csv = ['email,full_name,roll_number,attendance_pct',
      `ac1_${stamp}@assessly.local,Ac One,AC${stamp}1,90`, `ac2_${stamp}@assessly.local,Ac Two,AC${stamp}2,80`].join('\n');
    await request(app).post(`/api/admin/batches/${batchId}/import`).set(auth(adminToken)).send({ csv });
    const ids = (await pool.query('SELECT id FROM users WHERE email LIKE $1', [`ac%_${stamp}@assessly.local`])).rows;
    ids.forEach((r) => users.push(r.id));

    const a = await request(app).post('/api/teacher/assessments').set(auth(teacherToken))
      .send({ title: `AC test ${stamp}`, durationMinutes: 10, questionsPerAttempt: 1 });
    assessmentId = a.body.assessment.id;

    const first = await request(app).post(`/api/teacher/assessments/${assessmentId}/assign-class`).set(auth(teacherToken)).send({ batchId });
    expect(first.statusCode).toBe(200);
    expect(first.body.assigned).toBe(2);
    const again = await request(app).post(`/api/teacher/assessments/${assessmentId}/assign-class`).set(auth(teacherToken)).send({ batchId });
    expect(again.body.assigned).toBe(0);
    expect((await request(app).post(`/api/teacher/assessments/${assessmentId}/assign-class`).set(auth(teacherToken)).send({})).statusCode).toBe(400);
    expect((await request(app).post(`/api/teacher/assessments/${assessmentId}/assign-class`).set(auth(teacherToken))
      .send({ batchId: '00000000-0000-0000-0000-000000000000' })).statusCode).toBe(404);
  });
});
