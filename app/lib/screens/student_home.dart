import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../models.dart';
import '../session.dart';
import 'result_screen.dart';
import 'take_exam_screen.dart';

class StudentHome extends StatefulWidget {
  const StudentHome({super.key});

  @override
  State<StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<StudentHome> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final session = context.read<Session>();
    return Scaffold(
      appBar: AppBar(
        title: Text(_tab == 0 ? 'My exams' : 'My results'),
        actions: [
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
            onPressed: () => session.logout(),
          ),
        ],
      ),
      body: _tab == 0 ? const _ExamsTab() : const _ResultsTab(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment),
            label: 'Exams',
          ),
          NavigationDestination(
            icon: Icon(Icons.grade_outlined),
            selectedIcon: Icon(Icons.grade),
            label: 'Results',
          ),
        ],
      ),
    );
  }
}

Widget _errorView(String message, VoidCallback retry) {
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: retry, child: const Text('Try again')),
        ],
      ),
    ),
  );
}

Widget _emptyView(BuildContext context, IconData icon, String title, String hint) {
  final scheme = Theme.of(context).colorScheme;
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 64, color: scheme.outline),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(hint, textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
        ],
      ),
    ),
  );
}

// ------------------------------------------------------------------ Exams tab

class _ExamsTab extends StatefulWidget {
  const _ExamsTab();

  @override
  State<_ExamsTab> createState() => _ExamsTabState();
}

class _ExamsTabState extends State<_ExamsTab> {
  List<StudentExam> _exams = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final session = context.read<Session>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await session.api.get('/student/exams/') as List;
      if (!mounted) return;
      setState(() {
        _exams = data.map((e) => StudentExam.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      });
    } on ApiException catch (e) {
      if (e.status == 401) {
        await session.expire();
        return;
      }
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _start(StudentExam exam) async {
    if (exam.state == 'open') {
      final sure = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Start "${exam.title}"?'),
          content: Text(
            'You will have ${exam.duration} minutes (or less if the exam closes sooner). '
            'The timer starts now and cannot be paused.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Start')),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => TakeExamScreen(examId: exam.id)),
    );
    if (mounted) await _load();
  }

  Future<void> _viewResult(StudentExam exam) async {
    final api = context.read<Session>().api;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final data = await api.get('/attempts/${exam.attemptId}/result/') as Map;
      await navigator.push(
        MaterialPageRoute<void>(builder: (_) => ResultScreen(result: Map<String, dynamic>.from(data))),
      );
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Widget? _action(StudentExam e) {
    switch (e.state) {
      case 'open':
        return FilledButton.icon(
          onPressed: () => _start(e),
          icon: const Icon(Icons.play_arrow),
          label: const Text('Start'),
        );
      case 'in_progress':
        return FilledButton.icon(
          onPressed: () => _start(e),
          icon: const Icon(Icons.play_arrow),
          label: const Text('Continue'),
        );
      case 'submitted':
        return OutlinedButton.icon(
          onPressed: () => _viewResult(e),
          icon: const Icon(Icons.grade_outlined),
          label: const Text('View result'),
        );
      default:
        return null;
    }
  }

  Widget _info(IconData icon, String text) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Flexible(child: Text(text, style: TextStyle(fontSize: 13, color: color))),
      ],
    );
  }

  Widget _card(StudentExam e) {
    final scheme = Theme.of(context).colorScheme;
    final action = _action(e);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.title,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(e.subject, style: TextStyle(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _StatePill(e.state),
              ],
            ),
            const SizedBox(height: 12),
            _info(Icons.event_available_outlined, 'Opens ${formatDateTime(e.start)}'),
            const SizedBox(height: 6),
            _info(Icons.event_busy_outlined, 'Closes ${formatDateTime(e.end)}'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                _info(Icons.quiz_outlined, '${e.questionCount} questions'),
                _info(Icons.timer_outlined, '${e.duration} min'),
              ],
            ),
            if (action != null) ...[
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerRight, child: action),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _exams.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _errorView(_error!, _load);
    if (_exams.isEmpty) {
      return _emptyView(
        context,
        Icons.assignment_outlined,
        'No exams yet',
        'Exams assigned to you will appear here.',
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _exams.length,
        itemBuilder: (context, i) => _card(_exams[i]),
      ),
    );
  }
}

class _StatePill extends StatelessWidget {
  const _StatePill(this.state);

  final String state;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final (label, bg, fg) = switch (state) {
      'open' => ('Open now', Colors.green.shade50, Colors.green.shade800),
      'in_progress' => ('In progress', Colors.orange.shade50, Colors.orange.shade900),
      'submitted' => ('Submitted', s.primaryContainer, s.onPrimaryContainer),
      'upcoming' => ('Upcoming', s.surfaceContainerHighest, s.onSurfaceVariant),
      _ => ('Closed', s.surfaceContainerHighest, s.onSurfaceVariant),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
    );
  }
}

// ----------------------------------------------------------------- Results tab

class _ResultsTab extends StatefulWidget {
  const _ResultsTab();

  @override
  State<_ResultsTab> createState() => _ResultsTabState();
}

class _ResultsTabState extends State<_ResultsTab> {
  List<Map<String, dynamic>> _results = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final session = context.read<Session>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await session.api.get('/student/results/') as List;
      if (!mounted) return;
      setState(() {
        _results = data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    } on ApiException catch (e) {
      if (e.status == 401) {
        await session.expire();
        return;
      }
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _card(Map<String, dynamic> r) {
    final scheme = Theme.of(context).colorScheme;
    final percentage = r['percentage'] as num;
    final good = percentage >= 50;
    final bg = good ? Colors.green.shade50 : Colors.orange.shade50;
    final fg = good ? Colors.green.shade800 : Colors.orange.shade900;
    final when = formatDateTime(parseTime(r['submit_time']));
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => ResultScreen(result: r)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r['exam_title'] as String,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${r['subject']} · $when',
                      style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  '${formatNumber(percentage)}%',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _results.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _errorView(_error!, _load);
    if (_results.isEmpty) {
      return _emptyView(
        context,
        Icons.grade_outlined,
        'No results yet',
        'Your results will appear here after you submit an exam.',
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _results.length,
        itemBuilder: (context, i) => _card(_results[i]),
      ),
    );
  }
}