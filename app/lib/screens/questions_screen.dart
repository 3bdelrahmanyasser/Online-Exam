import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../models.dart';
import '../session.dart';
import 'question_form_screen.dart';

class QuestionsScreen extends StatefulWidget {
  const QuestionsScreen({super.key, required this.exam});

  final Exam exam;

  @override
  State<QuestionsScreen> createState() => _QuestionsScreenState();
}

class _QuestionsScreenState extends State<QuestionsScreen> {
  List<Question> _questions = [];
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
      final data = await session.api.get('/exams/${widget.exam.id}/questions/') as List;
      if (!mounted) return;
      setState(() {
        _questions = data.map((e) => Question.fromJson(Map<String, dynamic>.from(e as Map))).toList();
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

  Future<void> _openForm(Question? question) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuestionFormScreen(examId: widget.exam.id, question: question),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _delete(Question q) async {
    final api = context.read<Session>().api;
    final messenger = ScaffoldMessenger.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this question?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await api.delete('/questions/${q.id}/');
      if (mounted) await _load();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Widget _buildBody(bool draft) {
    if (_loading && _questions.isEmpty) return const Center(child: CircularProgressIndicator());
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
    final scheme = Theme.of(context).colorScheme;
    if (_questions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.quiz_outlined, size: 64, color: scheme.outline),
              const SizedBox(height: 12),
              Text('No questions yet', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                draft ? 'Tap "Add question" to create the first one.' : 'This exam has no questions.',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      );
    }
    final total = _questions.fold<int>(0, (sum, q) => sum + q.mark);
    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Pill('${_questions.length} questions', scheme.primaryContainer, scheme.onPrimaryContainer),
              _Pill('$total marks', scheme.secondaryContainer, scheme.onSecondaryContainer),
            ],
          ),
        ),
        for (var i = 0; i < _questions.length; i++) _questionCard(i, _questions[i], draft),
      ],
    );
  }

  Widget _choiceRow(Question q, String c) {
    final scheme = Theme.of(context).colorScheme;
    final correct = c == q.correctAnswer;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: correct ? Colors.green.shade50 : null,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: correct ? Colors.green.shade300 : scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(
            correct ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 18,
            color: correct ? Colors.green.shade700 : scheme.outline,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              c,
              style: TextStyle(fontWeight: correct ? FontWeight.w600 : FontWeight.normal),
            ),
          ),
        ],
      ),
    );
  }

  Widget _questionCard(int index, Question q, bool draft) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: draft ? () => _openForm(q) : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: scheme.primaryContainer,
                    child: Text(
                      '${index + 1}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        q.text,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _Pill(
                    '${q.mark} mark${q.mark == 1 ? '' : 's'}',
                    scheme.surfaceContainerHighest,
                    scheme.onSurfaceVariant,
                  ),
                  if (draft)
                    IconButton(
                      tooltip: 'Delete',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.delete_outline, color: scheme.error),
                      onPressed: () => _delete(q),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              for (final c in q.choices) _choiceRow(q, c),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.exam.isDraft;
    return Scaffold(
      appBar: AppBar(title: const Text('Questions')),
      body: _buildBody(draft),
      floatingActionButton: draft
          ? FloatingActionButton.extended(
              onPressed: () => _openForm(null),
              icon: const Icon(Icons.add),
              label: const Text('Add question'),
            )
          : null,
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, this.background, this.foreground);

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(20)),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: foreground),
      ),
    );
  }
}