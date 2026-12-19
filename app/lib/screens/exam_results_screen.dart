import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../api.dart';
import '../models.dart';
import '../session.dart';

class ExamResultsScreen extends StatefulWidget {
  const ExamResultsScreen({super.key, required this.exam});

  final Exam exam;

  @override
  State<ExamResultsScreen> createState() => _ExamResultsScreenState();
}

class _ExamResultsScreenState extends State<ExamResultsScreen> {
  Map<String, dynamic> _stats = {};
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  bool _exporting = false;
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
      final data = await session.api.get('/exams/${widget.exam.id}/results/') as Map;
      if (!mounted) return;
      setState(() {
        _stats = Map<String, dynamic>.from(data['stats'] as Map);
        _rows = (data['rows'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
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

  Future<void> _export(String type) async {
    final api = context.read<Session>().api;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    try {
      final bytes = await api.getBytes('/exams/${widget.exam.id}/export/?type=$type');
      final mime = type == 'xlsx'
          ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
          : 'text/csv';
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: mime)],
          fileNameOverrides: ['exam_${widget.exam.id}_results.$type'],
        ),
      );
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not share the file')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String _percent(dynamic value) => value == null ? '-' : '${formatNumber(value as num)}%';

  Widget _stat(IconData icon, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 105,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            children: [
              Icon(icon, size: 20, color: scheme.primary),
              const SizedBox(height: 6),
              Text(
                value,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> r) {
    final scheme = Theme.of(context).colorScheme;
    final name = (r['name'] as String?) ?? '';
    final email = (r['email'] as String?) ?? '';
    final status = r['status'] as String;
    final label = name.isNotEmpty ? name : email;
    final initial = label.isEmpty ? '?' : label[0].toUpperCase();

    String detail;
    Widget trailing;
    if (status == 'submitted') {
      final percentage = r['percentage'] as num?;
      final good = percentage != null && percentage >= 50;
      detail = 'Score ${formatNumber(r['score'] as num)} / ${formatNumber(r['total'] as num)}'
          ' · ${formatDateTime(parseTime(r['submit_time']))}';
      trailing = _Pill(
        _percent(percentage),
        good ? Colors.green.shade50 : Colors.orange.shade50,
        good ? Colors.green.shade800 : Colors.orange.shade900,
        large: true,
      );
    } else if (status == 'in_progress') {
      detail = 'Exam is in progress';
      trailing = _Pill('In progress', Colors.orange.shade50, Colors.orange.shade900);
    } else {
      detail = 'Has not started the exam';
      trailing = _Pill('Not started', scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: scheme.primaryContainer,
              child: Text(
                initial,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (name.isNotEmpty)
                    Text(email, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 2),
                  Text(detail, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing,
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && _rows.isEmpty) return const Center(child: CircularProgressIndicator());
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
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                _stat(Icons.people_outline, 'Students', '${_stats['assigned'] ?? 0}'),
                _stat(Icons.task_alt, 'Submitted', '${_stats['submitted'] ?? 0}'),
                _stat(Icons.functions, 'Average', _percent(_stats['average'])),
                _stat(Icons.trending_up, 'Highest', _percent(_stats['highest'])),
                _stat(Icons.trending_down, 'Lowest', _percent(_stats['lowest'])),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              'Students',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (_rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('No students are assigned to this exam.')),
            ),
          for (final r in _rows) _row(r),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Results: ${widget.exam.title}'),
        actions: [
          IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _load),
          PopupMenuButton<String>(
            tooltip: 'Export',
            icon: const Icon(Icons.download),
            enabled: !_exporting,
            onSelected: _export,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'xlsx', child: Text('Export as Excel')),
              PopupMenuItem(value: 'csv', child: Text('Export as CSV')),
            ],
          ),
        ],
        bottom: _exporting
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: _buildBody(),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, this.background, this.foreground, {this.large = false});

  final String text;
  final Color background;
  final Color foreground;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: large ? 12 : 10, vertical: large ? 8 : 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(large ? 12 : 20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: large ? 16 : 12,
          fontWeight: large ? FontWeight.bold : FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}