import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../session.dart';
import 'result_screen.dart';

class _Q {
  _Q.fromJson(Map<String, dynamic> json)
      : id = json['id'] as int,
        text = json['text'] as String,
        choices = List<String>.from(json['choices'] as List),
        mark = json['mark'] as int;

  final int id;
  final String text;
  final List<String> choices;
  final int mark;
}

class TakeExamScreen extends StatefulWidget {
  const TakeExamScreen({super.key, required this.examId});

  final int examId;

  @override
  State<TakeExamScreen> createState() => _TakeExamScreenState();
}

class _TakeExamScreenState extends State<TakeExamScreen> {
  late final Api _api;
  Timer? _tick;
  Timer? _autosave;

  bool _loaded = false;
  String? _loadError;
  int _attemptId = 0;
  String _title = '';
  List<_Q> _questions = [];
  final Map<int, String> _answers = {};
  late DateTime _deadline;
  Duration _offset = Duration.zero;
  Duration _left = Duration.zero;

  bool _dirty = false;
  bool _saveFailed = false;
  bool _submitting = false;
  bool _finished = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _api = context.read<Session>().api;
    _begin();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _autosave?.cancel();
    if (_loaded && _dirty && !_finished) {
      // Keep the last answers when the student leaves the screen.
      _api.put('/attempts/$_attemptId/save/', {'answers': _answerBody()}).catchError((_) => null);
    }
    super.dispose();
  }

  Future<void> _begin() async {
    try {
      final data = await _api.post('/student/exams/${widget.examId}/start/') as Map;
      if (!mounted) return;
      final exam = data['exam'] as Map;
      final saved = Map<String, dynamic>.from(data['answers'] as Map);
      setState(() {
        _attemptId = data['attempt_id'] as int;
        _title = exam['title'] as String;
        _questions = (data['questions'] as List)
            .map((q) => _Q.fromJson(Map<String, dynamic>.from(q as Map)))
            .toList();
        saved.forEach((key, value) => _answers[int.parse(key)] = value as String);
        _deadline = DateTime.parse(data['deadline'] as String);
        // The countdown follows the server's clock, not the phone's clock.
        _offset = DateTime.parse(data['server_time'] as String).difference(DateTime.now());
        _left = _remaining();
        _loaded = true;
      });
      _startTimers();
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    }
  }

  Duration _remaining() => _deadline.difference(DateTime.now().add(_offset));

  void _startTimers() {
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _finished) return;
      final left = _remaining();
      setState(() => _left = left);
      if (left <= Duration.zero && !_submitting) _submit();
    });
    _autosave = Timer.periodic(const Duration(seconds: 30), (_) => _save());
  }

  Map<String, String> _answerBody() => {for (final e in _answers.entries) '${e.key}': e.value};

  Future<void> _save() async {
    if (!_dirty || _submitting || _finished) return;
    _dirty = false;
    try {
      await _api.put('/attempts/$_attemptId/save/', {'answers': _answerBody()});
      if (mounted && _saveFailed) setState(() => _saveFailed = false);
    } on ApiException {
      _dirty = true;
      if (mounted) setState(() => _saveFailed = true);
    }
  }

  void _select(_Q q, String choice) {
    setState(() {
      _answers[q.id] = choice;
      _dirty = true;
    });
  }

  Future<void> _confirmSubmit() async {
    final unanswered = _questions.length - _answers.length;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Submit your answers?'),
        content: Text(
          '${unanswered > 0 ? 'You have $unanswered unanswered question(s). ' : 'You answered all the questions. '}'
          'You cannot change your answers after submitting.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep working')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit')),
        ],
      ),
    );
    if (sure == true) await _submit();
  }

  Future<void> _submit() async {
    if (_submitting || _finished) return;
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      final data = await _api.post('/attempts/$_attemptId/submit/', {'answers': _answerBody()}) as Map;
      _finished = true;
      _tick?.cancel();
      _autosave?.cancel();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => ResultScreen(result: Map<String, dynamic>.from(data))),
      );
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _submitError = e.message;
        });
      }
    }
  }

  String _clock(Duration d) {
    final total = d.isNegative ? 0 : d.inSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  Widget _banner(String message, {Widget? action}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: scheme.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(child: Text(message, style: TextStyle(color: scheme.onErrorContainer))),
          ?action ,
        ],
      ),
    );
  }

  Widget _choice(_Q q, String c) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _answers[q.id] == c;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: selected ? scheme.primaryContainer : Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: () => _select(q, c),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Row(
              children: [
                Icon(
                  selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: selected ? scheme.primary : scheme.outline,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(c, style: const TextStyle(fontSize: 15))),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _questionCard(int i, _Q q) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: scheme.primaryContainer,
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Question ${i + 1} of ${_questions.length} · ${q.mark} mark${q.mark == 1 ? '' : 's'}',
                  style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              q.text,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            for (final c in q.choices) _choice(q, c),
          ],
        ),
      ),
    );
  }

  Widget _progress() {
    final scheme = Theme.of(context).colorScheme;
    final total = _questions.length;
    final answered = _answers.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$answered of $total answered',
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: total == 0 ? 0 : answered / total,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
          ),
        ],
      ),
    );
  }

  Widget _timerPill(bool urgent) {
    final scheme = Theme.of(context).colorScheme;
    final bg = urgent ? scheme.errorContainer : scheme.primaryContainer;
    final fg = urgent ? scheme.onErrorContainer : scheme.onPrimaryContainer;
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.timer_outlined, size: 18, color: fg),
              const SizedBox(width: 6),
              Text(
                _clock(_left),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return Scaffold(
        appBar: AppBar(title: const Text('Exam')),
        body: Center(
          child: _loadError == null
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_loadError!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
                    ],
                  ),
                ),
        ),
      );
    }
    final urgent = _left.inSeconds < 60;
    return Scaffold(
      appBar: AppBar(
        title: Text(_title),
        actions: [_timerPill(urgent)],
      ),
      body: Column(
        children: [
          if (_saveFailed)
            _banner('Cannot save your answers. Check your connection. We will keep trying.'),
          if (_submitError != null)
            _banner(
              _submitError!,
              action: TextButton(onPressed: _submitting ? null : _submit, child: const Text('Retry')),
            ),
          _progress(),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _questions.length,
              itemBuilder: (context, i) => _questionCard(i, _questions[i]),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _submitting ? null : _confirmSubmit,
                  child: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Submit'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}