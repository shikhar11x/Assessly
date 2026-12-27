'use strict';

const express = require('express');
const { query } = require('./db');
const { authenticate, requireRole } = require('./middleware_auth');
const { handle } = require('./student_routes').helpers;

const router = express.Router();
router.use(authenticate, requireRole('student'));

const PCT = 'COALESCE(t.score / NULLIF(t.max_score, 0) * 100, 0)';
const r1 = (v) => Math.round(Number(v || 0) * 10) / 10;

// GET /api/student/dashboard - numbers for the student dashboard
router.get('/dashboard', handle(async (req, res) => {
  const uid = req.user.id;
  const sum = (await query(
    `SELECT count(*)::int AS done, avg(${PCT}) AS avg_pct, max(${PCT}) AS best_pct
     FROM attempts t WHERE t.student_id = $1 AND t.status <> 'in_progress'`, [uid])).rows[0];

  const pending = (await query(
    `SELECT count(*)::int AS n FROM assignments s JOIN assessments a ON a.id = s.assessment_id
     WHERE s.student_id = $1 AND a.is_published AND (a.ends_at IS NULL OR a.ends_at > now())
       AND NOT EXISTS (SELECT 1 FROM attempts t WHERE t.assessment_id = a.id AND t.student_id = $1 AND t.status <> 'in_progress')`,
    [uid])).rows[0].n;

  const trend = (await query(
    `SELECT t.id, a.title, ${PCT} AS pct, t.submitted_at
     FROM attempts t JOIN assessments a ON a.id = t.assessment_id
     WHERE t.student_id = $1 AND t.status <> 'in_progress'
     ORDER BY t.submitted_at DESC LIMIT 8`, [uid])).rows.reverse();

  const topics = (await query(
    `SELECT q.topic, count(*)::int AS answered, count(*) FILTER (WHERE an.is_correct)::int AS correct
     FROM answers an JOIN attempts t ON t.id = an.attempt_id JOIN questions q ON q.id = an.question_id
     WHERE t.student_id = $1 AND t.status <> 'in_progress' AND q.topic IS NOT NULL AND an.is_correct IS NOT NULL
     GROUP BY q.topic ORDER BY (count(*) FILTER (WHERE an.is_correct))::float / count(*) ASC, count(*) DESC LIMIT 8`,
    [uid])).rows;

  res.json({
    stats: { completed: sum.done, avgPct: r1(sum.avg_pct), bestPct: r1(sum.best_pct), pending },
    trend: trend.map((t) => ({ attemptId: t.id, title: t.title, pct: r1(t.pct), submittedAt: t.submitted_at })),
    topics: topics.map((x) => ({
      topic: x.topic, answered: x.answered, correct: x.correct, accuracyPct: Math.round((x.correct / x.answered) * 1000) / 10,
    })),
  });
}));

module.exports = router;
