import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_kit.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/auth_state.dart';
import 'assessment_page.dart';
import 'teacher_api.dart';
import 'teacher_dashboard.dart';

void _snack(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

/// Faculty home: sidebar pages Dashboard (0), Assessments (1) and Students & Batches (2).
class TeacherHome extends StatefulWidget {
  final int initialPage;
  const TeacherHome({super.key, this.initialPage = 0});
  @override
  State<TeacherHome> createState() => _TeacherHomeState();
}

class _TeacherHomeState extends State<TeacherHome> {
  late final TeacherApi _api = TeacherApi(context.read<ApiClient>());
  late int _page = widget.initialPage;

  static const _titles = ['Dashboard', 'Assessments', 'Students & Batches'];
  static const _navIndex = [0, 1, 5]; // position of each page in the faculty sidebar

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final Widget body;
    switch (_page) {
      case 0:
        body = TeacherDashboard(api: _api, name: auth.user!.fullName);
      case 1:
        body = _AssessmentsPage(api: _api);
      default:
        body = _ClassesPage(api: _api);
    }
    return AppShell(
      role: AppRole.faculty,
      selected: _navIndex[_page],
      onSelect: (i) {
        final p = _navIndex.indexOf(i);
        if (p >= 0) setState(() => _page = p);
      },
      appBar: AppBar(
        title: Text(_titles[_page]),
        actions: [
          const ThemeToggleButton(),
          IconButton(tooltip: 'Sign out', onPressed: auth.logout, icon: const Icon(Icons.logout_rounded)),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: body,
    );
  }
}

// ----------------------------------------------------------------- Assessments

class _AssessmentsPage extends StatefulWidget {
  final TeacherApi api;
  const _AssessmentsPage({required this.api});
  @override
  State<_AssessmentsPage> createState() => _AssessmentsPageState();
}

class _AssessmentsPageState extends State<_AssessmentsPage> {
  late Future<List<Map<String, dynamic>>> _f = widget.api.assessments();

  void _reload() => setState(() { _f = widget.api.assessments(); });

  Future<void> _create() async {
    final body = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const NewAssessmentDialog());
    if (body == null) return;
    try {
      await widget.api.createAssessment(body);
      if (mounted) _reload();
    } on ApiException catch (e) {
      if (mounted) _snack(context, e.message);
    }
  }

  Future<void> _open(Map<String, dynamic> a) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AssessmentDetailPage(assessment: a)));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _f,
      builder: (context, snap) {
        final list = snap.data;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: ListView(padding: const EdgeInsets.all(AppSpacing.pagePadding), children: [
              PageHeader(
                title: 'Your assessments',
                subtitle: list == null ? null : '${list.length} in total',
                trailing: FilledButton.icon(
                  key: const Key('new-assessment'),
                  onPressed: _create,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('New assessment'),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (snap.connectionState != ConnectionState.done)
                const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
              else if (snap.hasError)
                AppCard(
                  child: Column(children: [
                    Text(snap.error.toString()),
                    const SizedBox(height: AppSpacing.sm),
                    FilledButton(onPressed: _reload, child: const Text('Retry')),
                  ]),
                )
              else if (list!.isEmpty)
                const AppCard(child: Center(child: Text('No assessments yet. Create your first one.')))
              else
                for (final a in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: _AssessmentCard(a: a, onTap: () => _open(a)),
                  ),
            ]),
          ),
        );
      },
    );
  }
}

class _AssessmentCard extends StatelessWidget {
  final Map<String, dynamic> a;
  final VoidCallback onTap;
  const _AssessmentCard({required this.a, required this.onTap});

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
    final published = a['isPublished'] == true;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('assessment-${a['id']}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.cardPadding),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('${a['title']}', style: Theme.of(context).textTheme.titleMedium)),
              AppBadge(published ? 'Published' : 'Draft', tone: published ? BadgeTone.success : BadgeTone.neutral),
            ]),
            const SizedBox(height: AppSpacing.md - 4),
            Wrap(spacing: 18, runSpacing: 6, children: [
              _meta(context, Icons.timer_outlined, '${a['durationMinutes']} min'),
              _meta(context, Icons.quiz_outlined, '${a['questionCount'] ?? 0} in bank, ${a['questionsPerAttempt']} per student'),
              _meta(context, Icons.group_outlined, '${a['assignedCount'] ?? 0} assigned'),
              _meta(context, Icons.task_alt_outlined, '${a['submittedCount'] ?? 0} submitted'),
              _meta(context, Icons.event_available_outlined, 'Min attendance ${a['minAttendancePct']}%'),
            ]),
          ]),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------- Classes

class _ClassesPage extends StatefulWidget {
  final TeacherApi api;
  const _ClassesPage({required this.api});
  @override
  State<_ClassesPage> createState() => _ClassesPageState();
}

class _ClassesPageState extends State<_ClassesPage> {
  late final Future<List<Map<String, dynamic>>> _f = widget.api.classes();

  Future<void> _students(Map<String, dynamic> b) async {
    try {
      final list = await widget.api.classStudents(b['id'] as String);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('${b['name']} - ${b['section']} (${list.length} students)'),
          content: SizedBox(
            width: 520,
            child: list.isEmpty
                ? const Text('No students enrolled.')
                : ListView(shrinkWrap: true, children: [
                    for (final s in list)
                      ListTile(
                        dense: true,
                        title: Text('${s['fullName']}'),
                        subtitle: Text('${s['rollNumber'] ?? '-'}  |  ${s['email']}'),
                        trailing: Wrap(spacing: 6, children: [
                          AppBadge('${s['attendancePct']}% att.',
                              tone: (s['attendancePct'] as num) < 75 ? BadgeTone.warning : BadgeTone.neutral),
                          AppBadge(s['avgPct'] == null ? 'no scores' : 'avg ${s['avgPct']}%', tone: BadgeTone.success),
                        ]),
                      ),
                  ]),
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(d), child: const Text('Close'))],
        ),
      );
    } on ApiException catch (e) {
      if (mounted) _snack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return Center(child: Text(snap.error.toString()));
        final list = snap.data!;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: ListView(padding: const EdgeInsets.all(AppSpacing.pagePadding), children: [
              PageHeader(title: 'Your classes', subtitle: '${list.length} classes'),
              const SizedBox(height: AppSpacing.lg),
              if (list.isEmpty)
                const AppCard(
                  child: EmptyState(
                      title: 'No classes yet',
                      message: 'An admin creates batches and enrolls students.',
                      icon: Icons.groups_outlined))
              else
                Wrap(spacing: AppSpacing.gridGap, runSpacing: AppSpacing.gridGap, children: [
                  for (final b in list)
                    SizedBox(
                      width: 310,
                      child: Card(
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: Key('class-${b['id']}'),
                          onTap: () => _students(b),
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.cardPadding),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Expanded(
                                  child: Text('${b['name']} - ${b['section']}', style: Theme.of(context).textTheme.titleMedium),
                                ),
                                AppBadge('${b['year']}'),
                              ]),
                              const SizedBox(height: 2),
                              Text('${b['courseName']}', style: TextStyle(color: c.textSecondary, fontSize: 12)),
                              const SizedBox(height: AppSpacing.md),
                              Row(children: [
                                AppBadge('${b['studentCount']} students'),
                                const SizedBox(width: AppSpacing.sm),
                                AppBadge('${b['submissions']} submissions'),
                              ]),
                              const SizedBox(height: AppSpacing.md),
                              AppProgressBar(label: 'Average score', value: ((b['avgPct'] as num?) ?? 0).toDouble()),
                            ]),
                          ),
                        ),
                      ),
                    ),
                ]),
            ]),
          ),
        );
      },
    );
  }
}

// ----------------------------------------------------------- New assessment form

class NewAssessmentDialog extends StatefulWidget {
  const NewAssessmentDialog({super.key});
  @override
  State<NewAssessmentDialog> createState() => _NewAssessmentDialogState();
}

class _NewAssessmentDialogState extends State<NewAssessmentDialog> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _duration = TextEditingController(text: '30');
  final _count = TextEditingController(text: '5');
  final _att = TextEditingController(text: '75');
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _duration.dispose();
    _count.dispose();
    _att.dispose();
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    final dur = int.tryParse(_duration.text.trim());
    final cnt = int.tryParse(_count.text.trim());
    final att = double.tryParse(_att.text.trim());
    if (title.isEmpty) return setState(() => _error = 'Enter a title');
    if (dur == null || dur < 1 || dur > 600) return setState(() => _error = 'Duration must be 1-600 minutes');
    if (cnt == null || cnt < 1) return setState(() => _error = 'Questions per student must be at least 1');
    if (att == null || att < 0 || att > 100) return setState(() => _error = 'Attendance must be 0-100');
    Navigator.pop(context, {
      'title': title,
      'description': _desc.text.trim(),
      'durationMinutes': dur,
      'questionsPerAttempt': cnt,
      'minAttendancePct': att,
    });
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration d(String l) => InputDecoration(labelText: l);
    return AlertDialog(
      title: const Text('New assessment'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(key: const Key('na-title'), controller: _title, decoration: d('Title')),
            const SizedBox(height: 12),
            TextField(controller: _desc, decoration: d('Description (optional)'), maxLines: 2),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                  child: TextField(
                      key: const Key('na-duration'), controller: _duration, decoration: d('Minutes'), keyboardType: TextInputType.number)),
              const SizedBox(width: 12),
              Expanded(
                  child: TextField(
                      key: const Key('na-count'),
                      controller: _count,
                      decoration: d('Questions per student'),
                      keyboardType: TextInputType.number)),
            ]),
            const SizedBox(height: 12),
            TextField(
                key: const Key('na-attendance'),
                controller: _att,
                decoration: d('Minimum attendance %'),
                keyboardType: TextInputType.number),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(key: const Key('na-save'), onPressed: _save, child: const Text('Create')),
      ],
    );
  }
}
