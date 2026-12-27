'use strict';

// Student dashboard numbers. Needs Postgres migrated and the seeded quiz.
require('dotenv').config({ override: true, quiet: true });
process.env.NODE_ENV = 'test';

const request = require('supertest');
const { createApp } = require('../src/app');
const { pool } = require('../src/db');

const app = createApp();
const auth = (t) => ({ Authorization: `Bearer ${t}` });
const users = [];

afterAll(async () => {
  await pool.query('DELETE FROM users WHERE id = ANY($1::uuid[])', [users]);
  await pool.end();
});

describe('student dashboard (integration)', () => {
  it('is for students only', async () => {
    const t = await request(app).post('/api/auth/login').send({ email: 'teacher@assessly.local', password: 'Demo@12345' });
    expect((await request(app).get('/api/student/dashboard').set(auth(t.body.token))).statusCode).toBe(403);
  });

  it('counts a pending assessment, then a completed one', async () => {
    const email = `sd_${Date.now()}@assessly.local`;
    const r = await request(app).post('/api/auth/register').send({ email, password: 'Test@12345', fullName: 'SD' });
    users.push(r.body.user.id);
    const aId = (await pool.query("SELECT id FROM assessments WHERE title = 'DevOps Fundamentals Quiz'")).rows[0].id;
    await pool.query('INSERT INTO assignments (assessment_id, student_id) VALUES ($1, $2)', [aId, r.body.user.id]);

    const before = await request(app).get('/api/student/dashboard').set(auth(r.body.token));
    expect(before.statusCode).toBe(200);
    expect(before.body.stats).toMatchObject({ completed: 0, pending: 1 });

    const st = await request(app).post(`/api/student/assessments/${aId}/start`).set(auth(r.body.token));
    await request(app).post(`/api/student/attempts/${st.body.attempt.id}/submit`).set(auth(r.body.token));

    const after = await request(app).get('/api/student/dashboard').set(auth(r.body.token));
    expect(after.body.stats).toMatchObject({ completed: 1, pending: 0 });
    expect(after.body.trend).toHaveLength(1);
    expect(Array.isArray(after.body.topics)).toBe(true);
  });
});
