import 'dart:io';
import 'package:flutter/material.dart';
import '../models.dart';
import '../services/build_runner.dart';
import '../services/installer.dart';

class BuildScreen extends StatelessWidget {
  const BuildScreen({super.key, required this.runner});

  final BuildRunner runner;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(runner.record.projectName)),
      body: ListenableBuilder(
        listenable: runner,
        builder: (context, _) => _content(context),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final record = runner.record;
    final theme = Theme.of(context);
    final finished = record.isFinished;
    final ok = record.status == 'success';

    final Color iconColor = ok
        ? Colors.green
        : (finished ? theme.colorScheme.error : theme.colorScheme.primary);
    final IconData icon = ok ? Icons.check_circle : (finished ? Icons.error : Icons.sync);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: iconColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(statusLabel(record.status), style: theme.textTheme.titleMedium),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(runner.message),
                if (record.error != null) ...[
                  const SizedBox(height: 8),
                  Text(record.error!, style: TextStyle(color: theme.colorScheme.error)),
                ],
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: finished ? (ok ? 1.0 : null) : runner.progress,
                ),
              ],
            ),
          ),
        ),
        if (runner.steps.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('خطوات البناء', style: theme.textTheme.titleSmall),
          for (final s in runner.steps)
            ListTile(
              dense: true,
              leading: Icon(_stepIcon(s), color: _stepColor(context, s)),
              title: Text(s.name),
            ),
        ],
        if (ok && record.apkPath != null) ...[
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _install(context, record.apkPath!),
            icon: const Icon(Icons.install_mobile),
            label: const Text('تثبيت APK على هذا الهاتف'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _saveToDownloads(context, record.apkPath!),
            icon: const Icon(Icons.download),
            label: const Text('حفظ نسخة في مجلد التنزيلات'),
          ),
        ],
        if (runner.logs.isNotEmpty) ...[
          const SizedBox(height: 16),
          ExpansionTile(
            title: const Text('سجل البناء'),
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: SelectableText(
                  _tail(runner.logs),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  IconData _stepIcon(StepInfo s) {
    if (s.status == 'completed') {
      switch (s.conclusion) {
        case 'success':
          return Icons.check_circle;
        case 'failure':
          return Icons.error;
        case 'skipped':
          return Icons.remove_circle_outline;
        default:
          return Icons.check_circle_outline;
      }
    }
    if (s.status == 'in_progress') return Icons.sync;
    return Icons.radio_button_unchecked;
  }

  Color _stepColor(BuildContext context, StepInfo s) {
    if (s.conclusion == 'success') return Colors.green;
    if (s.conclusion == 'failure') return Theme.of(context).colorScheme.error;
    return Theme.of(context).colorScheme.primary;
  }

  String _tail(String text) {
    final lines = text.split('\n');
    return lines.length <= 300 ? text : lines.sublist(lines.length - 300).join('\n');
  }

  Future<void> _install(BuildContext context, String path) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ApkInstaller.install(path);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(e is AppException ? e.message : 'تعذّر فتح المثبّت.')),
      );
    }
  }

  Future<void> _saveToDownloads(BuildContext context, String path) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final dir = Directory('/storage/emulated/0/Download');
      if (!await dir.exists()) {
        throw AppException('مجلد التنزيلات غير متاح على هذا الجهاز.');
      }
      final safe = runner.record.projectName.replaceAll(RegExp(r'[^\w\-]+'), '_');
      final target = '${dir.path}/$safe.apk';
      await File(path).copy(target);
      messenger.showSnackBar(SnackBar(content: Text('تم الحفظ في: $target')));
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e is AppException
                ? e.message
                : 'تعذّر الحفظ في مجلد التنزيلات بسبب صلاحيات الهاتف. استخدم زر التثبيت مباشرة.',
          ),
        ),
      );
    }
  }
}
