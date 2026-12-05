import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/update/update_service.dart';

/// 检查更新；silent 为 true 时仅在发现新版本时提示。
Future<void> checkForUpdates(BuildContext context, {bool silent = false}) async {
  try {
    final current = await UpdateService.currentVersion();
    final info = await UpdateService.fetchLatest();
    await UpdateService.markChecked();
    if (!context.mounted) return;
    if (info == null || !UpdateService.isNewer(info.latestVersion, current)) {
      if (!silent) {
        _showMessage(context, '当前已是最新版本 v$current');
      }
      return;
    }
    await _showUpdateDialog(context, info, current);
  } catch (error) {
    if (silent || !context.mounted) return;
    _showMessage(context, '检查更新失败：$error');
  }
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<void> _showUpdateDialog(
  BuildContext context,
  UpdateInfo info,
  String current,
) async {
  final shouldUpdate = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('发现新版本 v${info.latestVersion}'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '当前版本 v$current'
              '${info.hasApk ? ' · ${_formatSize(info.apk!.size)}' : ''}',
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: SingleChildScrollView(
                child: Text(info.notes.isEmpty ? '暂无更新说明' : info.notes),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('稍后'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(info.hasApk ? '立即更新' : '前往下载'),
        ),
      ],
    ),
  );
  if (shouldUpdate != true || !context.mounted) return;

  if (!info.hasApk) {
    try {
      await UpdateService.openReleasePage(info.releaseUrl);
    } catch (error) {
      if (context.mounted) _showMessage(context, '打开下载页失败：$error');
    }
    return;
  }
  await _downloadAndInstall(context, info);
}

Future<void> _downloadAndInstall(BuildContext context, UpdateInfo info) async {
  final progress = ValueNotifier<double>(0);
  var dialogOpen = true;
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      title: const Text('正在下载更新'),
      content: ValueListenableBuilder<double>(
        valueListenable: progress,
        builder: (context, value, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(value: value > 0 ? value : null),
            const SizedBox(height: 12),
            Text('${(value * 100).toStringAsFixed(0)}%'),
          ],
        ),
      ),
    ),
  ));

  try {
    final file = await UpdateService.download(
      info.apk!,
      onProgress: (value) => progress.value = value,
    );
    if (dialogOpen && navigator.canPop()) {
      navigator.pop();
      dialogOpen = false;
    }
    await UpdateService.install(file);
  } catch (error) {
    if (dialogOpen && navigator.canPop()) {
      navigator.pop();
      dialogOpen = false;
    }
    if (context.mounted) _showMessage(context, '更新失败：$error');
  } finally {
    progress.dispose();
  }
}

String _formatSize(int bytes) {
  if (bytes <= 0) return '大小未知';
  final mb = bytes / (1024 * 1024);
  return mb >= 1 ? '${mb.toStringAsFixed(1)} MB' : '${(bytes / 1024).toStringAsFixed(0)} KB';
}
