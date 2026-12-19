import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../models.dart';
import '../session.dart';

class PublishScreen extends StatefulWidget {
  const PublishScreen({super.key, required this.exam});

  final Exam exam;

  @override
  State<PublishScreen> createState() => _PublishScreenState();
}

class _PublishScreenState extends State<PublishScreen> {
  List<Map<String, dynamic>> _students = [];
  final Set<int> _selected = {};
  bool _loading = true;
  bool _busy = false;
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
      final data = await session.api.get('/students/') as List;
      if (!mounted) return;
      setState(() {
        _students = data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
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

  void _toggleAll() {
    setState(() {
      if (_selected.length == _students.length) {
        _selected.clear();
      } else {
        _selected.addAll(_students.map((s) => s['id'] as int));
      }
    });
  }

  Future<void> _publish() async {
    final api = context.read<Session>().api;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Publish this exam?'),
        content: Text(
          'It will be available to ${_selected.length} student(s). '
          'After publishing you cannot edit it.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Publish')),
        ],
      ),
    );
    if (sure != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await api.post('/exams/${widget.exam.id}/publish/', {'student_ids': _selected.toList()});
      messenger.showSnackBar(const SnackBar(content: Text('The exam is published')));
      navigator.pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  Widget _studentTile(Map<String, dynamic> s) {
    final scheme = Theme.of(context).colorScheme;
    final name = (s['name'] as String?) ?? '';
    final email = s['email'] as String;
    final label = name.isNotEmpty ? name : email;
    final initial = label.isEmpty ? '?' : label[0].toUpperCase();
    final id = s['id'] as int;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: CheckboxListTile(
        secondary: CircleAvatar(
          backgroundColor: scheme.primaryContainer,
          child: Text(
            initial,
            style: TextStyle(fontWeight: FontWeight.bold, color: scheme.onPrimaryContainer),
          ),
        ),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(email),
        value: _selected.contains(id),
        onChanged: (checked) {
          setState(() {
            if (checked == true) {
              _selected.add(id);
            } else {
              _selected.remove(id);
            }
          });
        },
      ),
    );
  }

  Widget _buildList() {
    if (_loading && _students.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_students.isEmpty) {
      final scheme = Theme.of(context).colorScheme;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.people_outline, size: 64, color: scheme.outline),
              const SizedBox(height: 12),
              const Text(
                'There are no active students. Ask the administrator to add students.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 8),
      children: [
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          clipBehavior: Clip.antiAlias,
          child: CheckboxListTile(
            title: Text(
              'Select all (${_students.length})',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            value: _selected.length == _students.length,
            onChanged: (_) => _toggleAll(),
          ),
        ),
        for (final s in _students) _studentTile(s),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasQuestions = widget.exam.questionCount > 0;
    final canPublish = !_busy && _selected.isNotEmpty && hasQuestions;
    return Scaffold(
      appBar: AppBar(title: const Text('Publish exam')),
      body: Column(
        children: [
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Icon(Icons.publish, color: scheme.onPrimaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.exam.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Choose the students who can take this exam.',
                        style: TextStyle(color: scheme.onPrimaryContainer),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!hasQuestions)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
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
                      'Add at least one question before publishing.',
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(child: _buildList()),
          if (_error != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(_error!, style: TextStyle(color: scheme.onErrorContainer)),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: canPublish ? _publish : null,
                  icon: const Icon(Icons.publish),
                  label: Text('Publish to ${_selected.length} student(s)'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}