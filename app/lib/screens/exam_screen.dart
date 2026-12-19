import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../models.dart';
import '../session.dart';
import 'exam_form_screen.dart';
import 'exam_results_screen.dart';
import 'publish_screen.dart';
import 'questions_screen.dart';

class ExamScreen extends StatefulWidget {
  const ExamScreen({super.key, required this.examId});

  final int examId;

  @override
  State<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends State<ExamScreen> {
  Exam? _exam;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final session = context.read<Session>();
    setState(() => _error = null);
    try {
      final data = await session.api.get('/exams/${widget.examId}/') as Map;
      if (!mounted) return;
      setState(() => _exam = Exam.fromJson(Map<String, dynamic>.from(data)));
    } on ApiException catch (e) {
      if (e.status == 401) {
        await session.expire();
        return;
      }
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _go(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await _load();
  }

  Future<void> _delete() async {
    final api = context.read<Session>().api;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this exam?'),
        content: const Text('Its questions are deleted too. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await api.delete('/exams/${widget.examId}/');
      navigator.pop();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Widget _row(IconData icon, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(color: scheme.onSurfaceVariant)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final exam = _exam;
    if (exam == null) {
      if (_error != null) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(onPressed: _load, child: const Text('Try again')),
              ],
            ),
          ),
        );
      }
      return const Center(child: CircularProgressIndicator());
    }
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    exam.title,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(exam.subject, style: TextStyle(color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _StatusPill(isDraft: exam.isDraft),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                _row(Icons.event_available_outlined, 'Opens', formatDateTime(exam.start)),
                const Divider(height: 1),
                _row(Icons.event_busy_outlined, 'Closes', formatDateTime(exam.end)),
                const Divider(height: 1),
                _row(Icons.timer_outlined, 'Duration', '${exam.duration} minutes'),
                const Divider(height: 1),
                _row(Icons.quiz_outlined, 'Questions', '${exam.questionCount}'),
                const Divider(height: 1),
                _row(Icons.people_outline, 'Students', '${exam.studentCount}'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 20, color: scheme.onSurfaceVariant),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  exam.isDraft
                      ? 'This exam is a draft. Students cannot see it until you publish it.'
                      : 'This exam is published, so it can no longer be edited.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (exam.isDraft) ...[
          FilledButton.icon(
            onPressed: () => _go(PublishScreen(exam: exam)),
            icon: const Icon(Icons.publish),
            label: const Text('Publish'),
          ),
          const SizedBox(height: 8),
        ],
        if (!exam.isDraft) ...[
          FilledButton.icon(
            onPressed: () => _go(ExamResultsScreen(exam: exam)),
            icon: const Icon(Icons.bar_chart),
            label: const Text('Results'),
          ),
          const SizedBox(height: 8),
        ],
        OutlinedButton.icon(
          onPressed: () => _go(QuestionsScreen(exam: exam)),
          icon: const Icon(Icons.quiz),
          label: Text(exam.isDraft ? 'Questions (${exam.questionCount})' : 'View questions'),
        ),
        if (exam.isDraft) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _go(ExamFormScreen(exam: exam)),
            icon: const Icon(Icons.edit),
            label: const Text('Edit details'),
          ),
        ],
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: _delete,
          icon: const Icon(Icons.delete_outline),
          label: const Text('Delete exam'),
          style: OutlinedButton.styleFrom(
            foregroundColor: scheme.error,
            side: BorderSide(color: scheme.error.withValues(alpha: 0.5)),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Exam')),
      body: _buildBody(),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.isDraft});

  final bool isDraft;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = isDraft ? scheme.surfaceContainerHighest : Colors.green.shade50;
    final foreground = isDraft ? scheme.onSurfaceVariant : Colors.green.shade800;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(20)),
      child: Text(
        isDraft ? 'Draft' : 'Published',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: foreground),
      ),
    );
  }
}