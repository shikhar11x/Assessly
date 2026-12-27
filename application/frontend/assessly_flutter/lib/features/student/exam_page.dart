import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_widgets.dart';
import 'code_panel.dart';
import 'exam_api.dart';
import 'result_page.dart';
import 'student_api.dart';

class ExamQuestion {
  final String id;
  final String type;
  final String prompt;
  final List<String> options;
  final int marks;
  final List<Map<String, String>> samples;
  final String starter;
  int? selected;
  List<int> multi;
  String text;
  String? code;
  bool marked;

  ExamQuestion({
    required this.id,
    required this.type,
    required this.prompt,
    required this.options,
    required this.marks,
    required this.samples,
    this.starter = '',
    this.selected,
    List<int>? multi,
    this.text = '',
    this.code,
    this.marked = false,
  }) : multi = multi ?? [];

  factory ExamQuestion.fromJson(Map<String, dynamic> j, Map<String, dynamic>? a) => ExamQuestion(
        id: j['id'] as String,
        type: j['type'] as String,
        prompt: j['prompt'] as String,
        options: ((j['options'] as List?) ?? const []).map((e) => e.toString()).toList(),
        marks: j['marks'] as int,
        starter: (j['starterCode'] ?? '') as String,
        samples: ((j['sampleCases'] as List?) ?? const []).map((e) {
          final m = e as Map<String, dynamic>;
          return {'input': '${m['input']}', 'expected': '${m['expectedOutput']}'};
        }).toList(),
        selected: a?['selectedOption'] as int?,
        multi: ((a?['selectedOptions'] as List?) ?? const []).map((e) => (e as num).toInt()).toList(),
        text: (a?['textAnswer'] ?? '') as String,
        code: a?['code'] as String?,
        marked: (a?['markedForReview'] as bool?) ?? false,
      );

  bool get isChoice => type == 'mcq' || type == 'truefalse';
  bool get isTextual => const ['fill_blank', 'numeric', 'short', 'long'].contains(type);

  bool get answered {
    switch (type) {
      case 'mcq':
      case 'truefalse':
        return selected != null;
      case 'msq':
        return multi.isNotEmpty;
      case 'coding':
        return code != null && code!.trim().isNotEmpty;
      default:
        return text.trim().isNotEmpty;
    }
  }
}

class ExamPage extends StatefulWidget {
  final String attemptId;

  /// Clock override, used by tests to simulate the deadline passing.
  final DateTime Function()? now;
  const ExamPage({super.key, required this.attemptId, this.now});
  @override
  State<ExamPage> createState() => _ExamPageState();
}

class _ExamPageState extends State<ExamPage> with WidgetsBindingObserver {
  late final StudentApi _api;
  List<ExamQuestion> _qs = [];
  final Set<int> _visited = {0};
  final Map<String, TextEditingController> _ctrls = {};
  int _index = 0;
  bool _loading = true;
  String? _error;
  String? _saveError;

  DateTime _deadline = DateTime.now();
  int _remaining = 0;
  Timer? _ticker;

  bool _submitting = false;
  bool _closed = false;
  bool _autoSubmitted = false;
  Map<String, dynamic>? _result;

  int _tabSwitches = 0;
  bool _wasHidden = false;
  bool _warningOpen = false;

  Future<void> _saveQueue = Future.value();
  Timer? _debounce;
  ExamQuestion? _pending;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _api = StudentApi(context.read<ApiClient>());
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _debounce?.cancel();
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------- loading and timer ----------

  void _setRemaining(int seconds) {
    _remaining = seconds;
    _deadline = _now().add(Duration(seconds: seconds));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _api.attempt(widget.attemptId);
      final attempt = res['attempt'] as Map<String, dynamic>;
      final answers = <String, Map<String, dynamic>>{};
      for (final a in res['answers'] as List) {
        final m = a as Map<String, dynamic>;
        answers[m['questionId'] as String] = m;
      }
      _qs = (res['questions'] as List).map((e) {
        final m = e as Map<String, dynamic>;
        return ExamQuestion.fromJson(m, answers[m['id']]);
      }).toList();
      for (var i = 0; i < _qs.length; i++) {
        if (_qs[i].answered || _qs[i].marked) _visited.add(i);
      }
      _tabSwitches = (attempt['tabSwitches'] as int?) ?? 0;
      if (attempt['status'] != 'in_progress') {
        _closed = true;
        _result = attempt;
      } else {
        _setRemaining(attempt['remainingSeconds'] as int);
        _ticker?.cancel();
        _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      }
      if (mounted) setState(() => _loading = false);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.message;
        });
      }
    }
  }

  void _tick() {
    if (!mounted || _closed) return;
    final ms = _deadline.difference(_now()).inMilliseconds;
    final left = ms <= 0 ? 0 : (ms / 1000).ceil();
    setState(() => _remaining = left);
    if (left <= 0 && !_submitting) _submit(auto: true);
  }

  String _fmt(int s) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = s % 60;
    return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
  }

  String _num(num n) => n % 1 == 0 ? n.toStringAsFixed(0) : n.toStringAsFixed(2);

  // ---------- saving ----------

  void _queueSave(ExamQuestion q) {
    _saveQueue = _saveQueue.then((_) => _doSave(q));
  }

  Future<void> _doSave(ExamQuestion q) async {
    try {
      final r = await _api.saveAnswer(
        widget.attemptId,
        q.id,
        selectedOption: q.isChoice ? q.selected : null,
        selectedOptions: q.type == 'msq' ? q.multi : null,
        textAnswer: q.isTextual ? q.text : null,
        code: q.type == 'coding' ? q.code : null,
        marked: q.marked,
      );
      final rs = r['remainingSeconds'];
      if (rs is int && !_closed) _setRemaining(rs);
      if (mounted && _saveError != null) setState(() => _saveError = null);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 409) {
        await _refreshClosed();
      } else {
        setState(() => _saveError = 'Could not save your last change (${e.message}). It will retry on your next action.');
      }
    }
  }

  /// Text and code are saved about a second after the student stops typing.
  void _typed(ExamQuestion q) {
    _pending = q;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 900), _flush);
    setState(() {});
  }

  void _flush() {
    _debounce?.cancel();
    final q = _pending;
    if (q != null) {
      _pending = null;
      _queueSave(q);
    }
  }

  void _pick(ExamQuestion q, int i) {
    setState(() => q.selected = q.selected == i ? null : i);
    _queueSave(q);
  }

  void _toggleMulti(ExamQuestion q, int i) {
    setState(() => q.multi.contains(i) ? q.multi.remove(i) : q.multi.add(i));
    _queueSave(q);
  }

  void _toggleMark(ExamQuestion q) {
    setState(() => q.marked = !q.marked);
    _queueSave(q);
  }

  void _clear(ExamQuestion q) {
    setState(() {
      q.selected = null;
      q.multi.clear();
      q.text = '';
      _ctrls[q.id]?.clear();
    });
    _queueSave(q);
  }

  void _go(int i) {
    if (i < 0 || i >= _qs.length) return;
    _flush();
    setState(() {
      _index = i;
      _visited.add(i);
    });
  }

  // ---------- submit and close ----------

  Future<bool> _confirmSubmit() async {
    final unanswered = _qs.where((q) => !q.answered).length;
    final marked = _qs.where((q) => q.marked).length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Submit your exam?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(unanswered == 0
              ? 'You have answered every question.'
              : '$unanswered of ${_qs.length} questions are unanswered.'),
          if (marked > 0) Text('$marked marked for review.'),
          const SizedBox(height: 8),
          const Text('You cannot change your answers after submitting.'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep working')),
          FilledButton(key: const Key('confirm-submit'), onPressed: () => Navigator.pop(c, true), child: const Text('Submit')),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _submit({bool auto = false}) async {
    if (_submitting || _closed) return;
    if (!auto && !await _confirmSubmit()) return;
    if (!mounted) return;
    setState(() => _submitting = true);
    try {
      _flush();
      await _saveQueue; // make sure the last answers reached the server
      final res = await _api.submit(widget.attemptId);
      _ticker?.cancel();
      if (!mounted) return;
      setState(() {
        _closed = true;
        _submitting = false;
        _autoSubmitted = auto;
        _result = res['attempt'] as Map<String, dynamic>;
      });
    } on ApiException catch (e) {
      if (e.status == 409) {
        await _refreshClosed();
      } else if (mounted) {
        setState(() => _submitting = false);
        if (!auto) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _refreshClosed() async {
    try {
      final res = await _api.attempt(widget.attemptId);
      final a = res['attempt'] as Map<String, dynamic>;
      if (a['status'] == 'in_progress') return;
      _ticker?.cancel();
      if (mounted) {
        setState(() {
          _closed = true;
          _submitting = false;
          _autoSubmitted = a['status'] == 'expired';
          _result = a;
        });
      }
    } on ApiException catch (_) {}
  }

  Future<void> _leave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Leave the exam?'),
        content: const Text('Your timer keeps running. You can resume from the dashboard until time runs out.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Stay')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Leave')),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.of(context).pop();
  }

  // ---------- tab-switch detection ----------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_closed || _loading) return;
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) {
      if (!_wasHidden) {
        _wasHidden = true;
        _recordSwitch();
      }
    } else if (state == AppLifecycleState.resumed && _wasHidden) {
      _wasHidden = false;
      _showWarning();
    }
  }

  Future<void> _recordSwitch() async {
    setState(() => _tabSwitches++);
    try {
      final r = await _api.tabSwitch(widget.attemptId);
      final n = r['tabSwitches'];
      if (n is int && mounted) setState(() => _tabSwitches = n);
    } catch (_) {}
  }

  Future<void> _showWarning() async {
    if (_warningOpen || !mounted || _closed) return;
    _warningOpen = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: Theme.of(c).colorScheme.error, size: 36),
        title: const Text('Tab switch detected'),
        content: Text('You left the exam tab. This was recorded and your teacher can see it '
            '($_tabSwitches so far). Please stay on this page until you submit.'),
        actions: [
          FilledButton(key: const Key('warn-ok'), onPressed: () => Navigator.pop(c), child: const Text('I understand')),
        ],
      ),
    );
    _warningOpen = false;
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _closed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Assessment')),
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error!),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: const Text('Retry')),
          ]),
        ),
      );
    }
    if (_closed) return _closedView(context);
    if (_qs.isEmpty) {
      return Scaffold(appBar: AppBar(title: const Text('Assessment')), body: const Center(child: Text('This assessment has no questions.')));
    }
    return _examView(context);
  }

  Widget _closedView(BuildContext context) {
    final c = context.colors;
    final r = _result;
    final score = (r?['score'] as num?)?.toDouble();
    final max = (r?['maxScore'] as num?)?.toDouble();
    final pct = (score != null && max != null && max > 0) ? (score / max).clamp(0.0, 1.0).toDouble() : 0.0;
    final timeUp = _autoSubmitted || r?['status'] == 'expired';
    return Scaffold(
      appBar: AppBar(title: const Text('Assessment'), automaticallyImplyLeading: false, actions: const [ThemeToggleButton(), SizedBox(width: 8)]),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: AppCard(
              padding: const EdgeInsets.all(32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(timeUp ? Icons.timer_off_rounded : Icons.check_circle_rounded, size: 44, color: timeUp ? c.warning : c.success),
                const SizedBox(height: 12),
                Text(timeUp ? "Time's up" : 'Exam submitted', style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 4),
                Text(timeUp ? 'Your answers were submitted automatically.' : 'Your answers have been recorded.',
                    textAlign: TextAlign.center, style: TextStyle(color: c.textSecondary)),
                const SizedBox(height: 24),
                SizedBox(
                  width: 140,
                  height: 140,
                  child: Stack(fit: StackFit.expand, children: [
                    CircularProgressIndicator(value: pct, strokeWidth: 12, color: c.primary, backgroundColor: c.secondarySurface),
                    Center(
                      child: Text(score == null ? '-' : '${(pct * 100).round()}%', style: Theme.of(context).textTheme.headlineMedium),
                    ),
                  ]),
                ),
                const SizedBox(height: 16),
                Text(score != null && max != null ? '${_num(score)} / ${_num(max)}' : 'Score pending', style: Theme.of(context).textTheme.titleLarge),
                if (_tabSwitches > 0) ...[
                  const SizedBox(height: 8),
                  Text('Tab switches recorded: $_tabSwitches', style: TextStyle(color: c.danger)),
                ],
                const SizedBox(height: 8),
                Text('Short and long answers are marked by your teacher. Coding marks count only for code you submitted.',
                    textAlign: TextAlign.center, style: TextStyle(color: c.textSecondary, fontSize: 12)),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  key: const Key('view-result'),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ResultPage(attemptId: widget.attemptId))),
                  icon: const Icon(Icons.fact_check_outlined),
                  label: const Text('View detailed result'),
                ),
                const SizedBox(height: 12),
                FilledButton(key: const Key('back-dashboard'), onPressed: () => Navigator.of(context).pop(), child: const Text('Back to dashboard')),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _examView(BuildContext context) {
    final c = context.colors;
    final q = _qs[_index];
    final Color timerColor = _remaining <= 60 ? c.danger : (_remaining <= 300 ? c.warning : c.primary);

    return Scaffold(
      appBar: AppBar(
        title: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: timerColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.timer_outlined, size: 20, color: timerColor),
            const SizedBox(width: 8),
            Text(_fmt(_remaining), key: const Key('timer'), style: TextStyle(color: timerColor, fontWeight: FontWeight.bold, fontSize: 16)),
          ]),
        ),
        actions: [
          if (_tabSwitches > 0)
            Tooltip(
              message: 'Tab switches recorded',
              child: Chip(avatar: const Icon(Icons.warning_amber_rounded, size: 18), label: Text('$_tabSwitches')),
            ),
          const ThemeToggleButton(),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: FilledButton.icon(
              key: const Key('submit-exam'),
              onPressed: _submitting ? null : _submit,
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('Submit'),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 1000;
        final main = Column(children: [
          if (!wide) _strip(c),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(wide ? 24 : 16),
              child: Center(
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: _questionCard(q, c)),
              ),
            ),
          ),
          _actionBar(q, c),
        ]);
        if (!wide) return main;
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: main),
          SizedBox(width: 320, child: Padding(padding: const EdgeInsets.fromLTRB(0, 24, 24, 24), child: _sidePanel(c))),
        ]);
      }),
    );
  }

  Widget _pill(String text, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 13)),
      );

  static const _typeNames = {
    'mcq': 'Multiple choice',
    'msq': 'Multiple select',
    'truefalse': 'True / False',
    'fill_blank': 'Fill in the blank',
    'numeric': 'Numerical',
    'short': 'Short answer',
    'long': 'Long answer',
    'coding': 'Coding',
  };

  Widget _questionCard(ExamQuestion q, AppColors c) {
    return AppCard(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          _pill('Question ${_index + 1} of ${_qs.length}', c.primarySoft, c.primary),
          _pill(_typeNames[q.type] ?? q.type, c.secondarySurface, c.textSecondary),
          _pill('${q.marks} ${q.marks == 1 ? 'mark' : 'marks'}', c.secondarySurface, c.textSecondary),
          if (q.marked) Icon(Icons.flag_rounded, color: c.warning),
        ]),
        const SizedBox(height: 20),
        Text(q.prompt, style: Theme.of(context).textTheme.titleLarge?.copyWith(height: 1.4)),
        const SizedBox(height: 20),
        _input(q, c),
        if (_saveError != null)
          Padding(padding: const EdgeInsets.only(top: 12), child: Text(_saveError!, style: TextStyle(color: c.danger, fontSize: 13))),
      ]),
    );
  }

  Widget _input(ExamQuestion q, AppColors c) {
    switch (q.type) {
      case 'mcq':
      case 'truefalse':
        final opts = q.options.isEmpty && q.type == 'truefalse' ? const ['True', 'False'] : q.options;
        return Column(children: [
          for (var i = 0; i < opts.length; i++) _choice(opts[i], i, q.selected == i, false, () => _pick(q, i), c),
        ]);
      case 'msq':
        return Column(children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('Select all that apply.', style: TextStyle(color: c.textSecondary, fontSize: 13)),
            ),
          ),
          for (var i = 0; i < q.options.length; i++)
            _choice(q.options[i], i, q.multi.contains(i), true, () => _toggleMulti(q, i), c),
        ]);
      case 'coding':
        return CodePanel(
          key: ValueKey(q.id),
          attemptId: widget.attemptId,
          questionId: q.id,
          initialCode: q.code ?? q.starter,
          samples: q.samples,
          onChanged: (code) {
            q.code = code;
            _typed(q);
          },
        );
      default:
        return _textInput(q);
    }
  }

  Widget _textInput(ExamQuestion q) {
    final ctrl = _ctrls.putIfAbsent(q.id, () => TextEditingController(text: q.text));
    final lines = q.type == 'long' ? 10 : (q.type == 'short' ? 4 : 1);
    return TextField(
      key: const Key('text-answer'),
      controller: ctrl,
      minLines: lines,
      maxLines: q.type == 'long' ? 20 : (q.type == 'short' ? 8 : 1),
      keyboardType: q.type == 'numeric' ? const TextInputType.numberWithOptions(decimal: true, signed: true) : TextInputType.multiline,
      decoration: InputDecoration(
        hintText: switch (q.type) {
          'numeric' => 'Enter a number',
          'fill_blank' => 'Type your answer',
          'short' => 'Write a short answer',
          _ => 'Write your answer here',
        },
      ),
      onChanged: (v) {
        q.text = v;
        _typed(q);
      },
    );
  }

  Widget _choice(String label, int i, bool selected, bool multi, VoidCallback onTap, AppColors c) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: selected ? c.primarySoft : Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? c.primary : c.border, width: selected ? 1.5 : 1),
        ),
        child: InkWell(
          key: Key('opt-$i'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? c.primary : c.secondarySurface,
                  borderRadius: BorderRadius.circular(multi ? 8 : 15),
                ),
                child: selected
                    ? Icon(Icons.check, size: 18, color: Theme.of(context).colorScheme.onPrimary)
                    : Text(String.fromCharCode(65 + i), style: TextStyle(color: c.textSecondary, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 14),
              Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyLarge)),
            ]),
          ),
        ),
      ),
    );
  }

  // ---------- palette and summary ----------

  ({Color bg, Color fg, bool flag}) _look(int i, AppColors c) {
    final q = _qs[i];
    if (i == _index) return (bg: c.primary, fg: Theme.of(context).colorScheme.onPrimary, flag: q.marked);
    if (q.answered && q.marked) return (bg: c.success.withValues(alpha: 0.25), fg: c.success, flag: true);
    if (q.marked) return (bg: c.warning.withValues(alpha: 0.25), fg: c.warning, flag: true);
    if (q.answered) return (bg: c.success.withValues(alpha: 0.18), fg: c.success, flag: false);
    if (_visited.contains(i)) return (bg: c.danger.withValues(alpha: 0.14), fg: c.danger, flag: false);
    return (bg: c.secondarySurface, fg: c.textSecondary, flag: false);
  }

  Widget _tile(int i, AppColors c) {
    final look = _look(i, c);
    return Material(
      color: look.bg,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: Key('nav-$i'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => _go(i),
        child: SizedBox(
          width: 42,
          height: 42,
          child: Stack(alignment: Alignment.center, children: [
            Text('${i + 1}', style: TextStyle(color: look.fg, fontWeight: FontWeight.w700)),
            if (look.flag) Positioned(top: 3, right: 3, child: Icon(Icons.flag_rounded, size: 11, color: look.fg)),
          ]),
        ),
      ),
    );
  }

  Widget _strip(AppColors c) => SizedBox(
        height: 64,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          itemCount: _qs.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) => _tile(i, c),
        ),
      );

  Widget _summaryRow(String label, int n, Color tone, AppColors c) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: tone.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: c.text, fontSize: 13))),
          Text('$n', style: TextStyle(color: tone, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _legend(Color tone, String label, AppColors c) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 14, height: 14, decoration: BoxDecoration(color: tone.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 12, color: c.textSecondary)),
      ]);

  Widget _sidePanel(AppColors c) {
    final answered = _qs.where((q) => q.answered).length;
    final forReview = _qs.where((q) => q.marked).length;
    var notAnswered = 0;
    var notVisited = 0;
    for (var i = 0; i < _qs.length; i++) {
      if (_qs[i].answered) continue;
      if (_visited.contains(i)) {
        notAnswered++;
      } else {
        notVisited++;
      }
    }
    return SingleChildScrollView(
      child: Column(children: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Question palette', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [for (var i = 0; i < _qs.length; i++) _tile(i, c)]),
          ]),
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Exam Summary', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            _summaryRow('Answered', answered, c.success, c),
            _summaryRow('Not answered', notAnswered, c.danger, c),
            _summaryRow('For review', forReview, c.warning, c),
            _summaryRow('Not visited', notVisited, c.textSecondary, c),
            const SizedBox(height: 8),
            Wrap(spacing: 12, runSpacing: 6, children: [
              _legend(c.primary, 'Current', c),
              _legend(c.success, 'Answered', c),
              _legend(c.danger, 'Not answered', c),
              _legend(c.warning, 'Review', c),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _actionBar(ExamQuestion q, AppColors c) {
    final last = _index == _qs.length - 1;
    return Material(
      color: c.surface,
      child: Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('prev'),
                  onPressed: _index == 0 ? null : () => _go(_index - 1),
                  icon: const Icon(Icons.arrow_back_rounded),
                  label: const Text('Previous'),
                ),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton.icon(
                    key: const Key('mark'),
                    onPressed: () => _toggleMark(q),
                    style: OutlinedButton.styleFrom(side: BorderSide(color: c.warning), foregroundColor: c.warning),
                    icon: Icon(q.marked ? Icons.flag_rounded : Icons.outlined_flag_rounded),
                    label: Text(q.marked ? 'Marked' : 'Mark for Review'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('clear'),
                    onPressed: q.type == 'coding' || !q.answered ? null : () => _clear(q),
                    style: OutlinedButton.styleFrom(foregroundColor: c.danger),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Clear Response'),
                  ),
                ]),
                if (last)
                  FilledButton.icon(
                    key: const Key('finish'),
                    onPressed: _submitting ? null : _submit,
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Finish'),
                  )
                else
                  FilledButton.icon(
                    key: const Key('next'),
                    onPressed: () => _go(_index + 1),
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('Save & Next'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
