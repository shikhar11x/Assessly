'use strict';

/**
 * Demo classes with random students and quiz results, for screenshots and demos.
 * Safe to re-run: skips if demo data exists. Rebuild with: npm run seed:demo -- --reset
 * All demo students use the password Demo@12345. Never use this in a real deployment.
 */
require('dotenv').config({ quiet: true });
const crypto = require('crypto');
const bcrypt = require('bcryptjs');
const { Client } = require('pg');

const FIRST = ['Aarav', 'Vivaan', 'Aditya', 'Arjun', 'Ishaan', 'Kabir', 'Rohan', 'Rahul', 'Karan', 'Dev', 'Ananya', 'Diya',
  'Isha', 'Kavya', 'Meera', 'Neha', 'Priya', 'Riya', 'Saanvi', 'Sneha', 'Tanvi', 'Pooja', 'Nikhil', 'Siddharth', 'Manish', 'Aman'];
const LAST = ['Sharma', 'Verma', 'Singh', 'Gupta', 'Kumar', 'Mehta', 'Joshi', 'Patel', 'Reddy', 'Nair', 'Iyer', 'Das',
  'Bajpai', 'Mishra', 'Tiwari', 'Yadav', 'Chauhan', 'Malhotra', 'Kapoor', 'Bose'];

const DEPTS = [['DEMO-ENG', 'Engineering'], ['DEMO-CA', 'Computer Applications']];
const CLASSES = [
  { dept: 'DEMO-ENG', course: ['B.Tech Semester 1', 'BT-S1', 1], name: 'B.Tech Sem 1', prefix: 'BT1', size: 28, skill: 0.55 },
  { dept: 'DEMO-ENG', course: ['B.Tech Semester 3', 'BT-S3', 3], name: 'B.Tech Sem 3', prefix: 'BT3', size: 26, skill: 0.66 },
  { dept: 'DEMO-ENG', course: ['B.Tech Semester 5', 'BT-S5', 5], name: 'B.Tech Sem 5', prefix: 'BT5', size: 24, skill: 0.76 },
  { dept: 'DEMO-CA', course: ['BCA Semester 1', 'BCA-S1', 1], name: 'BCA Sem 1', prefix: 'BCA1', size: 30, skill: 0.62 },
];
const HARD_TOPICS = { Kubernetes: -0.22, Security: -0.18 };
const TOPIC_BY_PROMPT = [['%HTTP method%', 'Web & APIs'], ['%CI stand for%', 'CI/CD'], ['%Kubernetes object%', 'Kubernetes'],
  ['%Docker image%', 'Docker'], ['%port of PostgreSQL%', 'Databases'], ['%scans container images%', 'Security'],
  ['%In Git%', 'Git'], ['%deployment strategy%', 'Deployment']];

const rnd = (n) => crypto.randomInt(n);
const chance = (p) => rnd(1000) / 1000 < p;
const pick = (a) => a[rnd(a.length)];
const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
function shuffle(a) {
  const x = [...a];
  for (let i = x.length - 1; i > 0; i -= 1) { const j = rnd(i + 1); [x[i], x[j]] = [x[j], x[i]]; }
  return x;
}

async function wipe(c) {
  await c.query("DELETE FROM assessments WHERE title LIKE 'Demo Quiz%'");
  await c.query("DELETE FROM users WHERE email LIKE 'demo.%@assessly.local'");
  await c.query("DELETE FROM departments WHERE code IN ('DEMO-ENG', 'DEMO-CA')");
}

async function sitQuiz(c, assessmentId, mcqs, student, when, drift) {
  const chosen = shuffle(mcqs).slice(0, 5);
  const started = new Date(when.getTime() - rnd(3 * 3600000));
  const submitted = new Date(started.getTime() + (10 + rnd(15)) * 60000);
  const rows = chosen.map((q) => {
    const p = clamp(student.ability + drift + (HARD_TOPICS[q.topic] || 0), 0.05, 0.97);
    const ok = chance(p);
    const len = q.options.length;
    return { q, ok, selected: ok ? q.correct_option : (q.correct_option + 1 + rnd(len - 1)) % len };
  });
  const score = rows.reduce((n, r) => n + (r.ok ? r.q.marks : 0), 0);
  const max = rows.reduce((n, r) => n + r.q.marks, 0);
  const a = await c.query(
    `INSERT INTO attempts (assessment_id, student_id, question_ids, started_at, deadline_at, submitted_at, status, score, max_score, tab_switches)
     VALUES ($1,$2,$3,$4,$5,$6,'submitted',$7,$8,$9) RETURNING id`,
    [assessmentId, student.id, chosen.map((q) => q.id), started, new Date(started.getTime() + 30 * 60000), submitted, score, max,
      chance(0.12) ? 1 + rnd(3) : 0]);
  for (const r of rows) {
    await c.query(
      `INSERT INTO answers (attempt_id, question_id, selected_option, is_correct, marks_awarded)
       VALUES ($1,$2,$3,$4,$5)`, [a.rows[0].id, r.q.id, r.selected, r.ok, r.ok ? r.q.marks : 0]);
  }
}

async function run() {
  const client = new Client({ connectionString: process.env.DATABASE_URL });
  await client.connect();
  try {
    if (process.argv.includes('--reset')) { await wipe(client); console.log('Demo data removed.'); }
    const exists = await client.query("SELECT 1 FROM users WHERE email LIKE 'demo.%@assessly.local' LIMIT 1");
    if (exists.rows.length) { console.log('Demo data already present. Rebuild with: npm run seed:demo -- --reset'); return; }

    await client.query('BEGIN');
    const hash = await bcrypt.hash(process.env.SEED_PASSWORD || 'Demo@12345', 10);
    const deptId = {};
    for (const [code, name] of DEPTS) {
      deptId[code] = (await client.query('INSERT INTO departments (name, code) VALUES ($1,$2) RETURNING id', [name, code])).rows[0].id;
    }

    const students = [];
    const summary = [];
    for (const k of CLASSES) {
      const course = (await client.query('INSERT INTO courses (department_id, name, code, semester) VALUES ($1,$2,$3,$4) RETURNING id',
        [deptId[k.dept], ...k.course])).rows[0].id;
      const batch = (await client.query('INSERT INTO batches (course_id, name, section, year) VALUES ($1,$2,$3,$4) RETURNING id',
        [course, k.name, 'A', 2026])).rows[0].id;
      for (let i = 0; i < k.size; i += 1) {
        const first = pick(FIRST);
        const last = pick(LAST);
        const u = await client.query(
          `INSERT INTO users (email, password_hash, full_name, role, roll_number, attendance_pct)
           VALUES ($1,$2,$3,'student',$4,$5) RETURNING id`,
          [`demo.${first}.${last}${i + 1}.${k.prefix}@assessly.local`.toLowerCase(), hash, `${first} ${last}`,
            `${k.prefix}${String(i + 1).padStart(3, '0')}`, 55 + rnd(44)]);
        await client.query('INSERT INTO enrollments (batch_id, student_id) VALUES ($1,$2)', [batch, u.rows[0].id]);
        students.push({ id: u.rows[0].id, ability: clamp(k.skill + (rnd(31) - 15) / 100, 0.15, 0.95) });
      }
      summary.push(`${k.name}: ${k.size} students`);
    }

    const base = (await client.query("SELECT id, teacher_id FROM assessments WHERE title = 'DevOps Fundamentals Quiz'")).rows[0];
    if (base) {
      for (const [pattern, topic] of TOPIC_BY_PROMPT) {
        await client.query('UPDATE questions SET topic = $1 WHERE assessment_id = $2 AND prompt ILIKE $3 AND topic IS NULL', [topic, base.id, pattern]);
      }
      const rounds = [{ id: base.id, daysAgo: 21, drift: 0 }];
      for (const [n, daysAgo, drift] of [[1, 12, 0.04], [2, 4, 0.08]]) {
        const a = await client.query(
          `INSERT INTO assessments (teacher_id, title, description, duration_minutes, questions_per_attempt, min_attendance_pct, is_published)
           VALUES ($1, $2, 'Demo data', 30, 5, 0, TRUE) RETURNING id`, [base.teacher_id, `Demo Quiz: Mid-term ${n}`]);
        await client.query(
          `INSERT INTO questions (assessment_id, type, prompt, options, correct_option, marks, topic)
           SELECT $1, type, prompt, options, correct_option, marks, topic FROM questions WHERE assessment_id = $2 AND type = 'mcq'`,
          [a.rows[0].id, base.id]);
        rounds.push({ id: a.rows[0].id, daysAgo, drift });
      }
      for (const r of rounds) {
        const mcqs = (await client.query(
          "SELECT id, options, correct_option, marks, topic FROM questions WHERE assessment_id = $1 AND type = 'mcq'", [r.id])).rows;
        for (const s of students) {
          await client.query('INSERT INTO assignments (assessment_id, student_id) VALUES ($1,$2) ON CONFLICT DO NOTHING', [r.id, s.id]);
          if (chance(0.85)) await sitQuiz(client, r.id, mcqs, s, new Date(Date.now() - r.daysAgo * 86400000), r.drift);
        }
      }
      summary.push('3 quizzes with random submissions (topics: Kubernetes and Security are deliberately weak)');
    } else {
      summary.push('Skipped quizzes: run npm run seed first (DevOps Fundamentals Quiz not found)');
    }
    await client.query('COMMIT');
    console.log(`Demo data created:\n - ${summary.join('\n - ')}`);
  } catch (err) {
    await client.query('ROLLBACK').catch(() => {});
    throw err;
  } finally {
    await client.end();
  }
}

run().catch((e) => { console.error(e.message); process.exit(1); });
