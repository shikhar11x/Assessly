import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_kit.dart';
import '../../core/widgets/app_widgets.dart';
import 'teacher_api.dart';

num _n(Object? v) => (v as num?) ?? 0;
String _fmt(num v) => v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
String _short(String s) => s.length <= 9 ? s : '${s.substring(0, 8)}.';

/// Teacher dashboard: stat cards, score trend, weak topics and class comparison, per class or overall.
class TeacherDashboard extends StatefulWidget {
  final TeacherApi api;
  final String name;
  const TeacherDashboard({super.key, required this.api, required this.name});
  @override
  State<TeacherDashboard> createState() => _TeacherDashboardState();
}

class _TeacherDashboardState extends State<TeacherDashboard> {
  String? _batchId;
  Map<String, dynamic>? _data;
  List<Map<String, dynamic>> _classes = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await widget.api.dashboard(_batchId);
      if (!mounted) return;
      setState(() {
        _data = d;
        _classes = ((d['classes'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  Widget _selector() {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          key: const Key('class-selector'),
          value: _batchId,
          isDense: true,
          icon: Icon(Icons.expand_more_rounded, color: c.textSecondary),
          borderRadius: BorderRadius.circular(10),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('All classes')),
            for (final b in _classes)
              DropdownMenuItem<String?>(value: b['id'] as String, child: Text('${b['name']} - ${b['section']}')),
          ],
          onChanged: (v) {
            setState(() => _batchId = v);
            _load();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: ListView(padding: const EdgeInsets.all(AppSpacing.pagePadding), children: [
          PageHeader(
            title: 'Welcome, ${widget.name}',
            subtitle: 'See how your classes are doing',
            trailing: _classes.isEmpty ? null : _selector(),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_loading && _data == null)
            const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            AppCard(
              child: Column(children: [
                Text(_error!),
                const SizedBox(height: AppSpacing.sm),
                FilledButton(onPressed: _load, child: const Text('Retry')),
              ]),
            )
          else
            ..._content(c),
        ]),
      ),
    );
  }

  List<Widget> _content(AppColors c) {
    final d = _data!;
    final s = (d['stats'] as Map?) ?? const {};
    final trend = ((d['trend'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final weak = ((d['weakTopics'] as List?) ?? const []).cast<Map<String, dynamic>>();

    final tiles = <Widget>[
      StatCard(label: 'Students', value: _fmt(_n(s['students'])), icon: Icons.groups_outlined),
      StatCard(
          label: 'Assessments', value: _fmt(_n(s['assessments'])), hint: '${_fmt(_n(s['published']))} published',
          icon: Icons.assignment_outlined),
      StatCard(label: 'Submissions', value: _fmt(_n(s['submissions'])), icon: Icons.task_alt_rounded, accent: c.success),
      StatCard(label: 'Average score', value: '${_fmt(_n(s['avgPct']))}%', icon: Icons.insights_rounded, accent: c.warning),
      StatCard(
          label: 'Pass rate', value: '${_fmt(_n(s['passRate']))}%', hint: 'pass mark 40%', icon: Icons.verified_outlined,
          accent: c.success),
    ];

    Widget trendCard(bool fill) => SectionCard(
          title: 'Score trend',
          subtitle: 'Average score per assessment (hover a point for details)',
          fill: fill,
          child: TrendChart(
            values: [for (final t in trend) _n(t['avgPct']).toDouble()],
            labels: [for (final t in trend) _short('${t['title']}')],
            tooltips: [for (final t in trend) '${t['title']} (${t['submissions']} submissions)'],
            height: fill ? null : 220,
          ),
        );

    Widget weakCard(bool fill) {
      final body = weak.isEmpty
          ? const EmptyState(
              title: 'No topic data yet',
              message: 'Add a topic to your questions and collect submissions.',
              icon: Icons.track_changes_rounded)
          : Column(children: [
              for (final w in weak)
                AppProgressBar(
                  label: '${w['topic']} (${w['correct']}/${w['answered']})',
                  value: _n(w['accuracyPct']).toDouble(),
                  color: _n(w['accuracyPct']) < 50 ? c.danger : (_n(w['accuracyPct']) < 70 ? c.warning : c.success),
                ),
            ]);
      return SectionCard(
        title: 'Weak topics',
        subtitle: 'Lowest accuracy first',
        fill: fill,
        child: fill ? SingleChildScrollView(child: body) : body,
      );
    }

    final classCard = SectionCard(
      title: 'Class comparison',
      subtitle: 'Average score by class',
      child: _classes.isEmpty
          ? const EmptyState(
              title: 'No classes yet',
              message: 'An admin creates batches and enrolls students.',
              icon: Icons.groups_outlined)
          : Column(children: [
              for (final b in _classes)
                AppProgressBar(
                  label: '${b['name']} - ${b['section']}  |  ${b['studentCount']} students, ${b['submissions']} submissions',
                  value: _n(b['avgPct']).toDouble(),
                ),
            ]),
    );

    return [
      LayoutBuilder(builder: (context, box) {
        final cols = box.maxWidth >= 1000 ? 5 : (box.maxWidth >= 680 ? 3 : 2);
        final w = (box.maxWidth - AppSpacing.gridGap * (cols - 1)) / cols;
        return Wrap(spacing: AppSpacing.gridGap, runSpacing: AppSpacing.gridGap, children: [
          for (final t in tiles) SizedBox(width: w, child: t),
        ]);
      }),
      const SizedBox(height: AppSpacing.gridGap),
      LayoutBuilder(builder: (context, box) {
        if (box.maxWidth >= 900) {
          // equal height so the two cards line up
          return SizedBox(
            height: 400,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(flex: 3, child: trendCard(true)),
              const SizedBox(width: AppSpacing.gridGap),
              Expanded(flex: 2, child: weakCard(true)),
            ]),
          );
        }
        return Column(children: [trendCard(false), const SizedBox(height: AppSpacing.gridGap), weakCard(false)]);
      }),
      const SizedBox(height: AppSpacing.gridGap),
      classCard,
    ];
  }
}
