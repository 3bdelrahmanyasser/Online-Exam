import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../models.dart';
import '../session.dart';

class ExamFormScreen extends StatefulWidget {
  const ExamFormScreen({super.key, this.exam});

  final Exam? exam;

  @override
  State<ExamFormScreen> createState() => _ExamFormScreenState();
}

class _ExamFormScreenState extends State<ExamFormScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _subject;
  late final TextEditingController _duration;
  DateTime? _start;
  DateTime? _end;
  bool _busy = false;
  String? _error;

  bool get _isNew => widget.exam == null;

  @override
  void initState() {
    super.initState();
    final e = widget.exam;
    _title = TextEditingController(text: e?.title ?? '');
    _subject = TextEditingController(text: e?.subject ?? '');
    _duration = TextEditingController(text: e == null ? '30' : '${e.duration}');
    _start = e?.start;
    _end = e?.end;
  }

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    _duration.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime? initial) async {
    final base = initial ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(base),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_start == null || _end == null) {
      setState(() => _error = 'Choose the start time and the end time');
      return;
    }
    if (!_end!.isAfter(_start!)) {
      setState(() => _error = 'The end time must be after the start time');
      return;
    }
    final api = context.read<Session>().api;
    setState(() {
      _busy = true;
      _error = null;
    });
    final body = <String, dynamic>{
      'title': _title.text.trim(),
      'subject': _subject.text.trim(),
      'duration': int.parse(_duration.text.trim()),
      'start_time': _start!.toUtc().toIso8601String(),
      'end_time': _end!.toUtc().toIso8601String(),
    };
    try {
      if (_isNew) {
        await api.post('/exams/', body);
      } else {
        await api.patch('/exams/${widget.exam!.id}/', body);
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

  Widget _timeField(String label, DateTime? value, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.event),
        ),
        child: Text(value == null ? 'Choose' : formatDateTime(value)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(_isNew ? 'New exam' : 'Edit exam')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _title,
                    decoration: const InputDecoration(
                      labelText: 'Title',
                      prefixIcon: Icon(Icons.title),
                    ),
                    validator: (v) => (v ?? '').trim().isEmpty ? 'The title is required' : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _subject,
                    decoration: const InputDecoration(
                      labelText: 'Subject',
                      prefixIcon: Icon(Icons.menu_book_outlined),
                    ),
                    validator: (v) => (v ?? '').trim().isEmpty ? 'The subject is required' : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _duration,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Duration (minutes)',
                      prefixIcon: Icon(Icons.timer_outlined),
                    ),
                    validator: (v) {
                      final n = int.tryParse((v ?? '').trim());
                      if (n == null || n < 1) return 'Enter a number of minutes (1 or more)';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  _timeField('Opens at', _start, () async {
                    final picked = await _pick(_start);
                    if (picked != null) setState(() => _start = picked);
                  }),
                  const SizedBox(height: 16),
                  _timeField('Closes at', _end, () async {
                    final picked = await _pick(_end ?? _start);
                    if (picked != null) setState(() => _end = picked);
                  }),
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
                            child: Text(
                              _error!,
                              style: TextStyle(color: scheme.onErrorContainer),
                            ),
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
      ),
    );
  }
}