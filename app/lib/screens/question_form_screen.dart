import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../models.dart';
import '../session.dart';

class QuestionFormScreen extends StatefulWidget {
  const QuestionFormScreen({super.key, required this.examId, this.question});

  final int examId;
  final Question? question;

  @override
  State<QuestionFormScreen> createState() => _QuestionFormScreenState();
}

class _QuestionFormScreenState extends State<QuestionFormScreen> {
  final _text = TextEditingController();
  final _mark = TextEditingController(text: '1');
  final List<TextEditingController> _choices = [];
  final List<TextEditingController> _removed = [];
  String _type = 'mcq';
  String _trueFalse = 'True';
  int _correct = 0;
  bool _busy = false;
  String? _error;

  bool get _isNew => widget.question == null;

  @override
  void initState() {
    super.initState();
    final q = widget.question;
    if (q != null) {
      _text.text = q.text;
      _mark.text = '${q.mark}';
      _type = q.type;
      if (q.type == 'true_false') {
        _trueFalse = q.correctAnswer;
      } else {
        for (final c in q.choices) {
          _choices.add(TextEditingController(text: c));
        }
        final index = q.choices.indexOf(q.correctAnswer);
        _correct = index < 0 ? 0 : index;
      }
    }
    while (_choices.length < 4) {
      _choices.add(TextEditingController());
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _mark.dispose();
    for (final c in [..._choices, ..._removed]) {
      c.dispose();
    }
    super.dispose();
  }

  void _removeChoice(int i) {
    if (_choices.length <= 2) return;
    setState(() {
      _removed.add(_choices.removeAt(i));
      if (_correct == i) {
        _correct = 0;
      } else if (_correct > i) {
        _correct -= 1;
      }
    });
  }

  void _fail(String message) => setState(() => _error = message);

  Future<void> _save() async {
    final text = _text.text.trim();
    final mark = int.tryParse(_mark.text.trim());
    if (text.isEmpty) return _fail('Write the question');
    if (mark == null || mark < 1) return _fail('The mark must be 1 or more');

    List<String> choices;
    String correct;
    if (_type == 'true_false') {
      choices = ['True', 'False'];
      correct = _trueFalse;
    } else {
      correct = _choices[_correct].text.trim();
      choices = _choices.map((c) => c.text.trim()).where((c) => c.isNotEmpty).toList();
      if (choices.length < 2) return _fail('Add at least 2 choices');
      if (choices.toSet().length != choices.length) return _fail('The choices must be different');
      if (correct.isEmpty) return _fail('Tap the check icon beside the correct choice');
    }

    final api = context.read<Session>().api;
    setState(() {
      _busy = true;
      _error = null;
    });
    final body = <String, dynamic>{
      'text': text,
      'type': _type,
      'choices': choices,
      'correct_answer': correct,
      'mark': mark,
    };
    try {
      if (_isNew) {
        await api.post('/exams/${widget.examId}/questions/', body);
      } else {
        await api.patch('/questions/${widget.question!.id}/', body);
      }
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  Widget _sectionTitle(String title, [String? hint]) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (hint != null) ...[
          const SizedBox(height: 2),
          Text(hint, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
        ],
        const SizedBox(height: 10),
      ],
    );
  }

  List<Widget> _choiceEditor() {
    final scheme = Theme.of(context).colorScheme;
    return [
      _sectionTitle('Choices', 'Write the choices, then tap the check icon beside the correct one.'),
      for (var i = 0; i < _choices.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Correct answer',
                icon: Icon(
                  i == _correct ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: i == _correct ? Colors.green.shade600 : scheme.outline,
                ),
                onPressed: () => setState(() => _correct = i),
              ),
              Expanded(
                child: TextField(
                  controller: _choices[i],
                  decoration: InputDecoration(
                    hintText: 'Choice ${i + 1}',
                    isDense: true,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remove',
                icon: const Icon(Icons.close),
                onPressed: _choices.length > 2 ? () => _removeChoice(i) : null,
              ),
            ],
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => _choices.add(TextEditingController())),
          icon: const Icon(Icons.add),
          label: const Text('Add choice'),
        ),
      ),
    ];
  }

  List<Widget> _trueFalseEditor() {
    return [
      _sectionTitle('Correct answer', 'Choose the correct answer.'),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'True', label: Text('True'), icon: Icon(Icons.check)),
          ButtonSegment(value: 'False', label: Text('False'), icon: Icon(Icons.close)),
        ],
        selected: {_trueFalse},
        onSelectionChanged: (s) => setState(() => _trueFalse = s.first),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(_isNew ? 'New question' : 'Edit question')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'mcq',
                      label: Text('Choices'),
                      icon: Icon(Icons.list),
                    ),
                    ButtonSegment(
                      value: 'true_false',
                      label: Text('True / False'),
                      icon: Icon(Icons.rule),
                    ),
                  ],
                  selected: {_type},
                  onSelectionChanged: (s) => setState(() => _type = s.first),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _text,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Question',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 20),
                if (_type == 'mcq') ..._choiceEditor() else ..._trueFalseEditor(),
                const SizedBox(height: 16),
                TextField(
                  controller: _mark,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Mark',
                    prefixIcon: Icon(Icons.star_outline),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline, color: scheme.onErrorContainer),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(_error!, style: TextStyle(color: scheme.onErrorContainer)),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _busy ? null : _save,
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}