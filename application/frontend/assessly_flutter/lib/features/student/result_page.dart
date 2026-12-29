import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_kit.dart';
import '../../core/widgets/app_widgets.dart';
import 'exam_api.dart';
import 'student_api.dart';

const _passPct = 40;

String _num(num n) => n % 1 == 0 ? n.toStringAsFixed(0) : n.toStringAsFixed(2);

List<int> _ints(Object? v) => ((v as List?) ?? const []).map((e) => (e as num).toInt()).toList();

bool _isAnswered(Map<String, dynamic> q) {
  switch (q['type']) {
    case 'mcq':
    case 'truefalse':
      return q['selectedOption'] != null;
    case 'msq':
      return _ints(q['selectedOptions']).isNotEmpty;
    case 'coding':
      return q['status'] == 'graded' || ((q['marksAwarded'] as num?) ?? 0) > 0;
    default:
      return '${q['textAnswer'] ?? ''}'.trim().isNotEmpty;
  }
}

bool _manual(Map<String, dynamic> q) => q['type'] == 'short' || q['type'] == 'long';

/// Per-question breakdown of a closed attempt, with topic-based improvement hints.
class ResultPage extends StatefulWidget {
  final String attemptId;
  const ResultPage({super.key, required this.attemptId});
  @override
  State<ResultPage> createState() => _ResultPageState();
}

class _ResultPageState extends State<ResultPage> {
  late final Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = StudentApi(context.read<ApiClient>()).result(widget.attemptId);
  }

  Widget _option(String text, bool correct, bool picked, AppColors c) {
    final wrongPick = picked && !correct;
    final color = correct ? c.success : (wrongPick ? c.danger : c.textSecondary);
    final label = correct ? (picked ? 'Correct answer (your answer)' : 'Correct answer') : (picked ? 'Your answer' : '');
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: (correct || wrongPick) ? color : c.border),
        color: (correct || wrongPick) ? color.withValues(alpha: 0.08) : null,
      ),
      child: Row(children: [
        Icon(correct ? Icons.check_circle_rounded : (wrongPick ? Icons.cancel_rounded : Icons.circle_outlined), color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
        if (label.isNotEmpty) Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _line(String label, String value, AppColors c, {Color? tone}) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: c.textSecondary, fontSize: 12)),
          const SizedBox(height: 2),
          SelectableText(value.isEmpty ? '(not answered)' : value, style: TextStyle(color: tone ?? c.text)),
        ]),
      );

  Widget _body(Map<String, dynamic> q, AppColors c) {
    final opts = ((q['options'] as List?) ?? const []).map((e) => '$e').toList();
    switch (q['type']) {
      case 'mcq':
      case 'truefalse':
      case 'msq':
        final correct = q['type'] == 'msq' ? _ints(q['correctOptions']) : [if (q['correctOption'] != null) (q['correctOption'] as num).toInt()];
        final picked = q['type'] == 'msq' ? _ints(q['selectedOptions']) : [if (q['selectedOption'] != null) (q['selectedOption'] as num).toInt()];
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (picked.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('You did not answer this question.', style: TextStyle(color: c.danger))),
          for (var i = 0; i < opts.length; i++) _option(opts[i], correct.contains(i), picked.contains(i), c),
        ]);
      case 'fill_blank':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _line('Your answer', '${q['textAnswer'] ?? ''}', c, tone: q['isCorrect'] == true ? c.success : c.danger),
          _line('Accepted answers', '${q['correctText'] ?? ''}'.split('|').join('  /  '), c),
        ]);
      case 'numeric':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _line('Your answer', '${q['textAnswer'] ?? ''}', c, tone: q['isCorrect'] == true ? c.success : c.danger),
          _line('Correct answer', q['correctNumber'] == null ? '' : _num(q['correctNumber'] as num), c),
        ]);
      case 'short':
      case 'long':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _line('Your answer', '${q['textAnswer'] ?? ''}', c),
          if (_isAnswered(q)) Padding(padding: const EdgeInsets.only(top: 8), child: const AppBadge('Awaiting teacher marks', tone: BadgeTone.warning)),
        ]);
      default:
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(children: [
            Icon(Icons.code_rounded, size: 18, color: c.primary),
            const SizedBox(width: 8),
            Text(q['status'] == 'graded' ? 'Graded by test cases' : 'No code was submitted for this question',
                style: TextStyle(color: c.textSecondary)),
          ]),
        );
    }
  }

  Widget _question(int n, Map<String, dynamic> q, AppColors c) {
    final awarded = (q['marksAwarded'] as num?) ?? 0;
    final marks = q['marks'] as num;
    final topic = q['topic'] as String?;
    final tone = _manual(q) ? BadgeTone.warning : (awarded >= marks ? BadgeTone.success : (awarded > 0 ? BadgeTone.warning : BadgeTone.danger));
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.gridGap),
      child: AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Question $n', style: TextStyle(color: c.textSecondary, fontWeight: FontWeight.w600)),
            if (topic != null) ...[const SizedBox(width: 8), AppBadge(topic)],
            const Spacer(),
            AppBadge(_manual(q) ? 'Pending / ${_num(marks)}' : '${_num(awarded)} / ${_num(marks)}', tone: tone),
          ]),
          const SizedBox(height: 8),
          Text('${q['prompt']}', style: Theme.of(context).textTheme.titleMedium),
          _body(q, c),
          if (q['explanation'] != null && '${q['explanation']}'.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(10)),
              child: Text('${q['explanation']}', style: TextStyle(color: c.text, fontSize: 13)),
            ),
        ]),
      ),
    );
  }

  Widget _stat(String label, int n, Color tone, AppColors c) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(color: tone.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
          child: Column(children: [
            Text('$n', style: TextStyle(color: tone, fontSize: 20, fontWeight: FontWeight.w700)),
            Text(label, style: TextStyle(color: c.textSecondary, fontSize: 12)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('Detailed result'), actions: const [AppBarActions()]),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return Center(child: Text(snap.error.toString()));
          final a = snap.data!['attempt'] as Map<String, dynamic>;
          final list = (snap.data!['breakdown'] as List).cast<Map<String, dynamic>>();
          final score = (a['score'] as num?) ?? 0;
          final max = (a['maxScore'] as num?) ?? 0;
          final pct = max > 0 ? (score / max).clamp(0.0, 1.0).toDouble() : 0.0;
          final passed = pct * 100 >= _passPct;

          var correct = 0, wrong = 0, skipped = 0, pending = 0;
          final missed = <String, int>{};
          final seen = <String, int>{};
          for (final q in list) {
            final topic = (q['topic'] as String?) ?? 'General';
            seen[topic] = (seen[topic] ?? 0) + 1;
            if (_manual(q)) {
              if (_isAnswered(q)) { pending++; } else { skipped++; }
            } else if (!_isAnswered(q)) {
              skipped++;
              missed[topic] = (missed[topic] ?? 0) + 1;
            } else if (((q['marksAwarded'] as num?) ?? 0) >= (q['marks'] as num)) {
              correct++;
            } else {
              wrong++;
              missed[topic] = (missed[topic] ?? 0) + 1;
            }
          }
          final entries = missed.entries.toList()..sort((x, y) => y.value.compareTo(x.value));

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(padding: const EdgeInsets.all(AppSpacing.pagePadding), children: [
                AppCard(
                  child: Column(children: [
                    Row(children: [
                      SizedBox(
                        width: 104,
                        height: 104,
                        child: Stack(fit: StackFit.expand, children: [
                          CircularProgressIndicator(value: pct, strokeWidth: 9, color: passed ? c.success : c.warning, backgroundColor: c.secondarySurface),
                          Center(child: Text('${(pct * 100).round()}%', style: Theme.of(context).textTheme.titleLarge)),
                        ]),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${_num(score)} / ${_num(max)}', style: Theme.of(context).textTheme.headlineMedium),
                          const SizedBox(height: 4),
                          Text(a['status'] == 'expired' ? 'Submitted automatically when time ran out' : 'Submitted by you', style: TextStyle(color: c.textSecondary)),
                          const SizedBox(height: 8),
                          Wrap(spacing: 8, runSpacing: 6, children: [
                            AppBadge(passed ? 'Passed' : 'Needs improvement', tone: passed ? BadgeTone.success : BadgeTone.warning),
                            if ((a['tabSwitches'] as int? ?? 0) > 0) AppBadge('${a['tabSwitches']} tab switches', tone: BadgeTone.danger),
                          ]),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: AppSpacing.md),
                    Row(children: [
                      _stat('Correct', correct, c.success, c),
                      const SizedBox(width: 8),
                      _stat('Incorrect', wrong, c.danger, c),
                      const SizedBox(width: 8),
                      _stat('Skipped', skipped, c.textSecondary, c),
                      const SizedBox(width: 8),
                      _stat('Pending', pending, c.warning, c),
                    ]),
                  ]),
                ),
                const SizedBox(height: AppSpacing.gridGap),
                SectionCard(
                  title: 'Where to improve',
                  subtitle: 'Topics where you lost marks in this attempt',
                  child: entries.isEmpty
                      ? const EmptyState(title: 'Nothing to fix here', message: 'You got every auto-graded question right.', icon: Icons.emoji_events_outlined)
                      : Column(children: [
                          for (final e in entries)
                            AppProgressBar(
                              label: '${e.key}: ${e.value} of ${seen[e.key]} missed',
                              value: 100.0 * (seen[e.key]! - e.value) / seen[e.key]!,
                            ),
                        ]),
                ),
                const SizedBox(height: AppSpacing.gridGap),
                Text('Question review', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: AppSpacing.md),
                for (var i = 0; i < list.length; i++) _question(i + 1, list[i], c),
              ]),
            ),
          );
        },
      ),
    );
  }
}
