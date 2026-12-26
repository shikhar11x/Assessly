'use strict';

const express = require('express');
const { query } = require('./db');
const { authenticate, requireRole } = require('./middleware_auth');
const { handle, HttpError } = require('./student_routes').helpers;

const router = express.Router();
router.use(authenticate, requireRole('teacher', 'admin'));

const PASS_PCT = 40;
// $1 = user id, $2 = is admin, $3 = optional batch id
const MINE = '(a.teacher_id = $1 OR $2::boolean)';
const IN_BATCH = '($3::uuid IS NULL OR EXISTS (SELECT 1 FROM enrollments e WHERE e.batch_id = $3::uuid AND e.student_id = t.student_id))';
const PCT = 'COALESCE(t.score / NULLIF(t.max_score, 0) * 100, 0)';
const num = (v) => (v === null || v === undefined ? 0 : Number(v));
const r1 = (v) => Math.round(num(v) * 10) / 10;

async function classesFor(uid, admin) {
  const r = await query(
    `SELECT b.id, b.name, b.section, b.year, c.name AS course_name,
            (SELECT count(*)::int FROM enrollments e2 WHERE e2.batch_id = b.id) AS student_count,
            count(t.id)::int AS submissions,
            avg(COALESCE(t.score / NULLIF(t.max_score, 0) * 100, 0)) AS avg_pct
     FROM batches b JOIN courses c ON c.id = b.course_id
     LEFT JOIN enrollments e ON e.batch_id = b.id
     LEFT JOIN attempts t ON t.student_id = e.student_id AND t.status <> 'in_progress'
       AND t.assessment_id IN (SELECT a.id FROM assessments a WHERE a.teacher_id = $1 OR $2::boolean)
     GROUP BY b.id, c.name ORDER BY b.year DESC, c.name, b.name, b.section`, [uid, admin]);
  return r.rows.map((b) => ({
    id: b.id, name: b.name, section: b.section, year: b.year, courseName: b.course_name,
    studentCount: b.student_count, submissions: b.submissions, avgPct: r1(b.avg_pct),
  }));
}

// GET /api/teacher/dashboard?batchId= - numbers for the teacher dashboard (optionally for one class)
router.get('/dashboard', handle(async (req, res) => {
  const uid = req.user.id;
  const admin = req.user.role === 'admin';
  const batchId = req.query.batchId ? String(req.query.batchId) : null;
  const args = [uid, admin, batchId];

  const assess = (await query(
    `SELECT count(*)::int AS total, count(*) FILTER (WHERE a.is_published)::int AS published
     FROM assessments a WHERE ${MINE}`, [uid, admin])).rows[0];

  const students = batchId
    ? (await query('SELECT count(*)::int AS n FROM enrollments WHERE batch_id = $1', [batchId])).rows[0].n
    : (await query(
      `SELECT count(DISTINCT s.student_id)::int AS n FROM assignments s
       JOIN assessments a ON a.id = s.assessment_id WHERE ${MINE}`, [uid, admin])).rows[0].n;

  const sub = (await query(
    `SELECT count(*)::int AS submissions, avg(pct) AS avg_pct,
            100.0 * count(*) FILTER (WHERE pct >= ${PASS_PCT}) / NULLIF(count(*), 0) AS pass_rate
     FROM (SELECT ${PCT} AS pct FROM attempts t JOIN assessments a ON a.id = t.assessment_id
           WHERE t.status <> 'in_progress' AND ${MINE} AND ${IN_BATCH}) x`, args)).rows[0];

  const trend = (await query(
    `SELECT a.id, a.title, avg(${PCT}) AS avg_pct, count(*)::int AS n
     FROM attempts t JOIN assessments a ON a.id = t.assessment_id
     WHERE t.status <> 'in_progress' AND ${MINE} AND ${IN_BATCH}
     GROUP BY a.id, a.title ORDER BY max(t.submitted_at) DESC LIMIT 8`, args)).rows.reverse();

  const weak = (await query(
    `SELECT q.topic, count(*)::int AS answered, count(*) FILTER (WHERE an.is_correct)::int AS correct
     FROM answers an JOIN attempts t ON t.id = an.attempt_id
     JOIN questions q ON q.id = an.question_id JOIN assessments a ON a.id = t.assessment_id
     WHERE t.status <> 'in_progress' AND q.topic IS NOT NULL AND an.is_correct IS NOT NULL
       AND ${MINE} AND ${IN_BATCH}
     GROUP BY q.topic
     ORDER BY (count(*) FILTER (WHERE an.is_correct))::float / count(*) ASC, count(*) DESC LIMIT 6`, args)).rows;

  res.json({
    stats: {
      students, assessments: assess.total, published: assess.published, submissions: sub.submissions,
      avgPct: r1(sub.avg_pct), passRate: r1(sub.pass_rate),
    },
    trend: trend.map((t) => ({ assessmentId: t.id, title: t.title, avgPct: r1(t.avg_pct), submissions: t.n })),
    weakTopics: weak.map((w) => ({
      topic: w.topic, answered: w.answered, correct: w.correct, accuracyPct: Math.round((w.correct / w.answered) * 1000) / 10,
    })),
    classes: await classesFor(uid, admin),
  });
}));

router.get('/classes', handle(async (req, res) => {
  res.json({ classes: await classesFor(req.user.id, req.user.role === 'admin') });
}));

router.get('/classes/:id/students', handle(async (req, res) => {
  const r = await query(
    `SELECT u.id, u.full_name, u.email, u.roll_number, u.attendance_pct, count(t.id)::int AS submissions,
            avg(COALESCE(t.score / NULLIF(t.max_score, 0) * 100, 0)) AS avg_pct
     FROM enrollments e JOIN users u ON u.id = e.student_id
     LEFT JOIN attempts t ON t.student_id = u.id AND t.status <> 'in_progress'
       AND t.assessment_id IN (SELECT a.id FROM assessments a WHERE a.teacher_id = $2 OR $3::boolean)
     WHERE e.batch_id = $1 GROUP BY u.id ORDER BY u.roll_number NULLS LAST, u.email`,
    [req.params.id, req.user.id, req.user.role === 'admin']);
  res.json({
    students: r.rows.map((s) => ({
      id: s.id, fullName: s.full_name, email: s.email, rollNumber: s.roll_number,
      attendancePct: Number(s.attendance_pct), submissions: s.submissions,
      avgPct: s.submissions ? r1(s.avg_pct) : null,
    })),
  });
}));

// POST /api/teacher/assessments/:id/assign-class - body { batchId }: assigns every enrolled student
router.post('/assessments/:id/assign-class', handle(async (req, res) => {
  const batchId = req.body && req.body.batchId;
  if (typeof batchId !== 'string') throw new HttpError(400, 'batchId is required');
  const admin = req.user.role === 'admin';
  const a = await query('SELECT 1 FROM assessments WHERE id = $1 AND (teacher_id = $2 OR $3::boolean)', [req.params.id, req.user.id, admin]);
  if (!a.rows[0]) throw new HttpError(404, 'Assessment not found');
  const b = await query('SELECT 1 FROM batches WHERE id = $1', [batchId]);
  if (!b.rows[0]) throw new HttpError(404, 'Class not found');
  const r = await query(
    `INSERT INTO assignments (assessment_id, student_id)
     SELECT $1, e.student_id FROM enrollments e WHERE e.batch_id = $2 ON CONFLICT DO NOTHING`, [req.params.id, batchId]);
  res.json({ assigned: r.rowCount });
}));

module.exports = router;
