import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/importer/importer.dart' as importer;
import '../../state/library_state.dart';

class ScanProgressDialog extends ConsumerStatefulWidget {
  const ScanProgressDialog({super.key});

  @override
  ConsumerState<ScanProgressDialog> createState() => _ScanProgressDialogState();
}

class _ScanProgressDialogState extends ConsumerState<ScanProgressDialog> {
  StreamSubscription<importer.ImportProgress>? _subscription;
  importer.ImportProgress _progress = const importer.ImportProgress(
    total: 0,
    completed: 0,
    succeeded: 0,
    failed: 0,
    duplicates: 0,
  );

  @override
  void initState() {
    super.initState();
    _subscription = ref
        .read(libraryServiceProvider.notifier)
        .importProgressStream
        .listen(_onProgress, onError: (_) {});
  }

  void _onProgress(importer.ImportProgress progress) {
    if (mounted) {
      setState(() => _progress = progress);
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = _progress.total;
    final completed = _progress.completed;
    final percent = total > 0 ? completed / total : 0.0;

    return AlertDialog(
      title: const Text('Importing Books'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(value: percent),
          const SizedBox(height: 16),
          Text(
            _progress.currentFile ?? 'Preparing...',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withOpacity(0.7),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildStat(context, theme, 'Total', '$_progress.total'),
              _buildStat(context, theme, 'Succeeded', '$_progress.succeeded'),
              _buildStat(context, theme, 'Failed', '$_progress.failed'),
              _buildStat(context, theme, 'Duplicates', '$_progress.duplicates'),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Run in Background'),
        ),
      ],
    );
  }

  Widget _buildStat(
    BuildContext context,
    ThemeData theme,
    String label,
    String value,
  ) {
    return Column(
      children: [
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface.withOpacity(0.5),
            fontSize: 10,
          ),
        ),
      ],
    );
  }
}