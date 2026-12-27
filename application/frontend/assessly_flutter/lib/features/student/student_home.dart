import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_kit.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/auth_state.dart';
import 'exam_page.dart';
import 'result_page.dart';
import 'student_api.dart';

num _n(Object? v) => (v as num?) ?? 0;
String _f(num v) => v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
String _short(String s) => s.length <= 9 ? s : '${s.substring(0, 8)}.';

class StudentHome extends StatefulWidget {
  const StudentHome({super.key});
  @override
  State<StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<StudentHome> {
  late final StudentApi _api = StudentApi(context.read<ApiClient>());
  late Future<(DashboardData, Map<String, dynamic>?)> _future = _load();

  Future<(DashboardData, Map<String, dynamic>?)> _load() async {
    final d = await _api.dashboard();
    final s = await _api.stats();
    return (d, s);
  }

  void _reload() => setState(() { _future = _load(); });

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _open(AssessmentItem a) async {
    try {
      if (a.closed && a.attemptId != null) {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ResultPage(attemptId: a.attemptId!)));
        return;
      }
      String attemptId;
      if (a.inProgress && a.attemptId != null) {
        attemptId = a.attemptId!;
      } else {
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text('Start "${a.title}"?'),
            content: Text('The ${a.durationMinutes}-minute timer starts immediately and cannot be paused. '
                'You get ${a.questionsPerAttempt} randomly chosen questions and only one attempt.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
              FilledButton(key: const Key('confirm-start'), onPressed: () => Navigator.pop(c, true), child: const Text('Start now')),
            ],
          ),
        );
        if (ok != true) return;
        attemptId = await _api.start(a.id);
      }
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ExamPage(attemptId: attemptId)));
      if (mounted) _reload();
    } on ApiException catch (e) {
      _snack(e.message);
      if (mounted) _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    return AppShell(
      role: AppRole.student,
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          const ThemeToggleButton(),
          IconButton(tooltip: 'Refresh', onPressed: _reload, icon: const Icon(Icons.refresh_rounded)),
          IconButton(tooltip: 'Sign out', onPressed: auth.logout, icon: const Icon(Icons.logout_rounded)),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: FutureBuilder<(DashboardData, Map<String, dynamic>?)>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(snap.error.toString()),
                const SizedBox(height: 12),
                FilledButton(onPressed: _reload, child: const Text('Retry')),
              ]),
            );
          }
          final (data, stats) = snap.data!;
          return _body(context, auth.user!.fullName, data, stats);
        },
      ),
    );
  }

  Widget _body(BuildContext context, String name, DashboardData data, Map<String, dynamic>? extra) {
    final c = context.colors;
    final s = (extra?['stats'] as Map?) ?? const {};
    final trend = ((extra?['trend'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final topics = ((extra?['topics'] as List?) ?? const []).cast<Map<String, dynamic>>();

    final tiles = <Widget>[
      StatCard(
        label: 'Attendance',
        value: '${data.attendancePct.toStringAsFixed(0)}%',
        icon: Icons.event_available_outlined,
        accent: data.attendancePct < 75 ? c.warning : c.success,
      ),
      if (extra != null) ...[
        StatCard(label: 'Completed', value: _f(_n(s['completed'])), icon: Icons.task_alt_rounded, accent: c.success),
        StatCard(label: 'Average score', value: '${_f(_n(s['avgPct']))}%', icon: Icons.insights_rounded),
        StatCard(label: 'Best score', value: '${_f(_n(s['bestPct']))}%', icon: Icons.emoji_events_outlined, accent: c.warning),
        StatCard(label: 'Pending', value: _f(_n(s['pending'])), hint: 'to attempt', icon: Icons.pending_actions_outlined),
      ],
    ];

    final trendCard = SectionCard(
      title: 'Your score trend',
      subtitle: 'Recent assessments',
      child: TrendChart(
        values: [for (final t in trend) _n(t['pct']).toDouble()],
        labels: [for (final t in trend) _short('${t['title']}')],
        height: 200,
      ),
    );
    final topicCard = SectionCard(
      title: 'Topic mastery',
      subtitle: 'Weakest first',
      child: topics.isEmpty
          ? const EmptyState(title: 'No topic data yet', message: 'Complete an assessment to see your strengths.', icon: Icons.track_changes_rounded)
          : Column(children: [
              for (final t in topics)
                AppProgressBar(label: '${t['topic']}', value: _n(t['accuracyPct']).toDouble()),
            ]),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: ListView(padding: const EdgeInsets.all(AppSpacing.pagePadding), children: [
          PageHeader(title: 'Welcome, $name', subtitle: 'Your assessments and progress'),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(builder: (context, box) {
            final cols = box.maxWidth >= 1000 ? 5 : (box.maxWidth >= 680 ? 3 : 2);
            final w = (box.maxWidth - AppSpacing.gridGap * (cols - 1)) / cols;
            return Wrap(spacing: AppSpacing.gridGap, runSpacing: AppSpacing.gridGap, children: [
              for (final t in tiles) SizedBox(width: w, child: t),
            ]);
          }),
          if (extra != null) ...[
            const SizedBox(height: AppSpacing.gridGap),
            LayoutBuilder(builder: (context, box) {
              if (box.maxWidth >= 900) {
                return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(flex: 3, child: trendCard),
                  const SizedBox(width: AppSpacing.gridGap),
                  Expanded(flex: 2, child: topicCard),
                ]);
              }
              return Column(children: [trendCard, const SizedBox(height: AppSpacing.gridGap), topicCard]);
            }),
          ],
          const SizedBox(height: AppSpacing.xl),
          Text('Your assessments', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.md),
          if (data.assessments.isEmpty)
            const AppCard(child: EmptyState(title: 'No assessments assigned yet', icon: Icons.assignment_outlined)),
          for (final a in data.assessments)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _AssessmentCard(item: a, attendance: data.attendancePct, onOpen: () => _open(a)),
            ),
        ]),
      ),
    );
  }
}

class _AssessmentCard extends StatelessWidget {
  final AssessmentItem item;
  final double attendance;
  final VoidCallback onOpen;
  const _AssessmentCard({required this.item, required this.attendance, required this.onOpen});

  Widget _meta(BuildContext context, IconData icon, String text) {
    final c = context.colors;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 16, color: c.textSecondary),
      const SizedBox(width: 4),
      Text(text, style: TextStyle(color: c.textSecondary, fontSize: 13)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final a = item;
    final locked = !a.eligible && !a.closed && !a.inProgress;

    final String badge;
    final BadgeTone tone;
    if (a.closed) {
      badge = 'Finished';
      tone = BadgeTone.neutral;
    } else if (a.inProgress) {
      badge = 'In progress';
      tone = BadgeTone.warning;
    } else if (locked) {
      badge = 'Locked';
      tone = BadgeTone.danger;
    } else {
      badge = 'Ready';
      tone = BadgeTone.success;
    }

    final Widget action;
    if (a.closed) {
      final txt = a.score != null && a.maxScore != null
          ? '${a.score!.toStringAsFixed(a.score! % 1 == 0 ? 0 : 2)} / ${a.maxScore!.toStringAsFixed(0)}'
          : 'Submitted';
      action = FilledButton.tonalIcon(
        key: Key('action-${a.id}'),
        onPressed: onOpen,
        icon: const Icon(Icons.fact_check_outlined, size: 18),
        label: Text('Completed: $txt'),
      );
    } else if (a.inProgress) {
      action = FilledButton(key: Key('action-${a.id}'), onPressed: onOpen, child: const Text('Resume'));
    } else if (locked) {
      action = const FilledButton(onPressed: null, child: Text('Not eligible'));
    } else {
      action = FilledButton(key: Key('action-${a.id}'), onPressed: onOpen, child: const Text('Start'));
    }

    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.assignment_outlined, color: c.primary),
          ),
          const SizedBox(width: AppSpacing.md - 2),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.title, style: Theme.of(context).textTheme.titleMedium),
              if (a.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(a.description, style: TextStyle(color: c.textSecondary, fontSize: 13)),
                ),
            ]),
          ),
          const SizedBox(width: AppSpacing.sm),
          AppBadge(badge, tone: tone),
        ]),
        const SizedBox(height: AppSpacing.md),
        Wrap(spacing: 18, runSpacing: 6, children: [
          _meta(context, Icons.timer_outlined, '${a.durationMinutes} min'),
          _meta(context, Icons.quiz_outlined, '${a.questionsPerAttempt} questions'),
          _meta(context, Icons.event_available_outlined, 'Min attendance ${a.minAttendancePct.toStringAsFixed(0)}%'),
        ]),
        if (locked)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm + 2),
            child: Text(
              'Attendance ${attendance.toStringAsFixed(0)}% is below the required ${a.minAttendancePct.toStringAsFixed(0)}%.',
              style: TextStyle(color: c.danger, fontSize: 13),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        Align(alignment: Alignment.centerRight, child: action),
      ]),
    );
  }
}
