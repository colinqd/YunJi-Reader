import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/database/tables.dart' show uuid;
import '../../core/importer/importer.dart' as importer;
import '../../core/library_service.dart';
import '../../core/platform/platform_path.dart';
import '../../l10n/app_localizations.dart';
import '../../state/library_state.dart';

const _safChannel = MethodChannel('com.example.yunji/saf');

typedef _Source = ({String path, String name, String folder, PlatformFile? pickedFile});

enum _ScanDirectoryChoice { common, pick }

class ImportDialog extends ConsumerStatefulWidget {
  final String? initialDirectoryId;
  final String? targetDirectoryId;

  const ImportDialog({super.key, this.initialDirectoryId, this.targetDirectoryId});

  @override
  ConsumerState<ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends ConsumerState<ImportDialog> {
  bool _busy = false;
  importer.CancelToken? _cancelToken;
  importer.ImportProgress? _progress;
  String? _safListingUri;

  String? get _targetId => widget.targetDirectoryId ?? widget.initialDirectoryId;

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  void _cancel() {
    _cancelToken?.cancel();
    final uri = _safListingUri;
    if (uri != null) unawaited(_cancelSafListing(uri));
  }

  Future<void> _cancelSafListing(String uri) async {
    try {
      await _safChannel.invokeMethod<void>('cancelListFiles', uri);
    } on PlatformException {
      // Dart still stops before starting any more writes.
    } on MissingPluginException {
      // Dart still stops before starting any more writes.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final cancelToken = _cancelToken;
    final progress = _progress;
    final targetId = _targetId;
    final targetName = targetId == null ? null : ref.watch(directoryByIdProvider(targetId)).valueOrNull?.name;

    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(cancelToken == null ? l10n.importTitle : '正在导入…'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (targetName != null) ...[
                Text('目标目录：$targetName'),
                const SizedBox(height: 8),
              ],
              if (cancelToken == null) ...[
                _buildOption(
                  context, theme,
                  icon: Icons.add,
                  title: l10n.bookshelfImportButton,
                  subtitle: '选择电子书文件',
                  onTap: _busy ? null : _importFiles,
                ),
                const SizedBox(height: 8),
                _buildOption(
                  context, theme,
                  icon: Icons.folder_open_outlined,
                  title: l10n.importDirectory,
                  subtitle: '在当前位置按所选文件夹层级导入',
                  onTap: _busy ? null : _importDirectory,
                ),
                const SizedBox(height: 8),
                _buildOption(
                  context, theme,
                  icon: Icons.auto_awesome_outlined,
                  title: l10n.scanStarted,
                  subtitle: '扫描已设置的监视目录',
                  onTap: _busy ? null : _autoImport,
                ),
              ] else ...[
                Text(cancelToken.isCancelled
                    ? '正在停止导入，已写入的结果会保留。'
                    : progress?.currentFile ?? '正在准备文件…'),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: progress == null || progress.total == 0
                      ? null : progress.percentage.clamp(0.0, 1.0),
                ),
                if (progress != null && progress.total > 0) ...[
                  const SizedBox(height: 8),
                  Text('${progress.completed}/${progress.total} · '
                      '${progress.succeeded} 成功，${progress.failed} 失败，${progress.duplicates} 重复'),
                ],
              ],
            ],
          ),
        ),
        actions: [
          if (cancelToken == null)
            TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: Text(l10n.importCancel),
            )
          else
            TextButton(
              onPressed: cancelToken.isCancelled ? null : () => setState(_cancel),
              child: const Text('取消导入'),
            ),
        ],
      ),
    );
  }

  Widget _buildOption(
    BuildContext context,
    ThemeData theme, {
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: theme.colorScheme.outline.withValues(alpha: 0.2),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: theme.colorScheme.primary.withValues(alpha: 0.08),
              ),
              child: Icon(icon, color: theme.colorScheme.primary, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _importFiles() => _runImport((service, batchId) async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: PlatformPath.supportedExtensions.toList(),
      allowMultiple: true,
      withData: true,
    );
    if (!mounted || result == null || result.files.isEmpty) return null;
    return _startTask((token) => _importSources(
      service, batchId, token,
      [for (final file in result.files) (path: file.path ?? '', name: file.name, folder: '', pickedFile: file)],
      baseDirectoryId: _targetId,
    ));
  });

  Future<void> _importDirectory() => _runImport((service, batchId) async {
    final path = await _pickDirectory();
    if (!mounted || path == null) return null;
    final name = await _showCategoryNameDialog();
    if (!mounted || name == null) return null;
    final parent = _targetId;
    return _startTask((token) async {
      final failures = <importer.FailedFile>[];
      final sources = PlatformPath.isContentUri(path)
          ? await _listSafSources(path, token, failures)
          : [for (final file in await service.scanDirectory(path, maxDepth: 5)) (
              path: file.filePath,
              name: p.basename(file.filePath),
              folder: p.dirname(p.relative(file.filePath, from: path)).replaceAll('\\', '/'),
              pickedFile: null as PlatformFile?,
            )];
      return _importSources(
        service, batchId, token, sources,
        baseDirectoryId: parent, rootName: name, scanningFailures: failures,
      );
    });
  });

  Future<void> _autoImport() => _runImport((service, batchId) async {
    final watched = await service.getWatchedDirectories();
    if (!mounted) return null;
    if (watched.isEmpty) {
      final choice = await showDialog<_ScanDirectoryChoice>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('设置扫描目录'),
          content: const Text('还没有添加监视目录。可以现在选择一个文件夹，之后「开始扫描」只扫描已添加的目录。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(_ScanDirectoryChoice.common),
              child: const Text('扫描常见目录'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(_ScanDirectoryChoice.pick),
              child: const Text('选择目录'),
            ),
          ],
        ),
      );
      if (!mounted || choice == null) return null;
      if (choice == _ScanDirectoryChoice.common) {
        return _startTask((token) => service.autoImport(
          directoryId: _targetId, importBatchId: batchId,
          onProgress: _reportProgress, cancelToken: token,
        ));
      }
      final path = await _pickDirectory();
      if (!mounted || path == null) return null;
      await service.addWatchedDirectory(path);
      ref.invalidate(watchedDirectoriesProvider);
      // 进入此分支时 watched 为空，重新读取即可拿到刚添加的目录。
      watched.addAll(await service.getWatchedDirectories());
    }

    return _startTask((token) async {
      final failures = <importer.FailedFile>[];
      final sources = <_Source>[];
      for (final directory in watched) {
        if (token.isCancelled) break;
        final rootName = PlatformPath.directoryName(directory.path);
        _reportProgress(importer.ImportProgress(
          total: sources.length, completed: 0, succeeded: 0,
          failed: failures.length, duplicates: 0,
          currentFile: '扫描：$rootName',
        ));
        if (PlatformPath.isContentUri(directory.path)) {
          try {
            final found = await _listSafSources(directory.path, token, failures);
            sources.addAll(found.map((source) => (
              path: source.path,
              name: source.name,
              folder: source.folder.isEmpty ? rootName : '$rootName/${source.folder}',
              pickedFile: null,
            )));
          } catch (e) {
            failures.add(importer.FailedFile(
              filePath: directory.path,
              reason: '扫描目录失败，请重新授权：$e',
            ));
          }
        } else {
          try {
            final files = await service.scanDirectory(
              directory.path,
              maxDepth: directory.includeSubdirectories ? directory.maxDepth : 0,
            );
            for (final file in files) {
              final relative = p.relative(file.filePath, from: directory.path);
              final folder = relative == '.' ? '' : p.dirname(relative).replaceAll('\\', '/');
              sources.add((
                path: file.filePath,
                name: p.basename(file.filePath),
                folder: folder == '.' ? rootName : '$rootName/$folder',
                pickedFile: null,
              ));
            }
          } catch (e) {
            failures.add(importer.FailedFile(
              filePath: directory.path,
              reason: '扫描目录失败：$e',
            ));
          }
        }
      }
      if (token.isCancelled) {
        return importer.BatchImportResult(
          total: sources.length + failures.length,
          succeeded: 0, failed: failures.length, duplicates: 0,
          failedFiles: failures,
        );
      }
      return _importSources(
        service, batchId, token, sources,
        baseDirectoryId: _targetId, scanningFailures: failures,
      );
    });
  });

  Future<void> _runImport(
    Future<importer.BatchImportResult?> Function(LibraryService service, String batchId) run,
  ) async {
    if (_busy) return;
    final route = ModalRoute.of(context);
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final service = await ref.read(libraryServiceProvider.future).timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (service == null) throw StateError(l10n.errorLoadLibrary);
      final result = await run(service, uuid.v4());
      if (!mounted || result == null) return;
      final cancelled = _cancelToken?.isCancelled ?? false;
      final messenger = ScaffoldMessenger.of(context);
      final navigator = route?.navigator;
      final details = result.failedFiles;
      final summary = cancelled ? '已取消导入，已写入的结果保留' : '导入完成';
      messenger.showSnackBar(SnackBar(
        content: Text('$summary：${result.succeeded} 成功，${result.failed} 失败，${result.duplicates} 重复'),
        duration: Duration(seconds: details.isEmpty ? 3 : 5),
        action: details.isEmpty || navigator == null ? null : SnackBarAction(
          label: '查看详情',
          onPressed: () => _showFailedFilesDetail(navigator, details),
        ),
      ));
      // Do not pop any route that was opened while this operation was pending.
      if (!cancelled && route?.isCurrent == true) navigator?.pop();
    } catch (e) {
      if (!mounted) return;
      final message = e is TimeoutException
          ? '书库初始化超时，请稍后重试'
          : _cancelToken?.isCancelled == true
              ? '已取消导入，已写入的结果保留。停止时发生错误：$e'
              : '${l10n.importFailed}: $e';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) {
        if (_cancelToken != null) {
          ref.invalidate(recentBooksProvider);
          ref.invalidate(favoriteBooksProvider);
        }
        setState(() {
          _busy = false;
          _progress = null;
          _cancelToken = null;
        });
      }
    }
  }

  Future<importer.BatchImportResult> _startTask(
    Future<importer.BatchImportResult> Function(importer.CancelToken token) run,
  ) {
    final token = importer.CancelToken();
    setState(() => _cancelToken = token);
    return run(token);
  }

  void _reportProgress(importer.ImportProgress progress) {
    if (mounted) setState(() => _progress = progress);
  }

  Future<importer.BatchImportResult> _importSources(
    LibraryService service,
    String batchId,
    importer.CancelToken token,
    List<_Source> sources, {
    required String? baseDirectoryId,
    String? rootName,
    List<importer.FailedFile> scanningFailures = const [],
  }) async {
    final failures = [...scanningFailures];
    final dirIds = <String, String?>{};
    int succeeded = 0, duplicates = 0, processed = 0;
    final total = sources.length + scanningFailures.length;

    Future<String?> directoryFor(String folder) async {
      if (token.isCancelled) return null;
      if (dirIds.containsKey(folder)) return dirIds[folder];
      final parent = folder.isEmpty ? baseDirectoryId : await directoryFor(
        folder.contains('/') ? folder.substring(0, folder.lastIndexOf('/')) : '',
      );
      final name = folder.isEmpty ? rootName : folder.split('/').last;
      if (name == null || token.isCancelled) return parent;
      final siblings = parent == null ? await service.getRootDirectories() : await service.getChildDirectories(parent);
      if (token.isCancelled) return null;
      final existing = siblings.where((dir) => dir.name == name).firstOrNull;
      return dirIds[folder] = existing?.id ?? (await service.createDirectory(name, parentId: parent)).id;
    }

    for (final source in sources) {
      if (token.isCancelled) break;
      _reportProgress(importer.ImportProgress(
        total: total, completed: processed + scanningFailures.length, succeeded: succeeded,
        failed: failures.length, duplicates: duplicates, currentFile: source.name,
      ));
      final displayPath = source.path.isEmpty ? source.name : source.path;
      try {
        final uri = PlatformPath.isContentUri(source.path) ? source.path : null;
        String localPath = source.path;
        if (uri != null) {
          localPath = await PlatformPath.toLocalPath(uri, strict: true);
        } else if (localPath.isEmpty || !await File(localPath).exists()) {
          final bytes = source.pickedFile?.bytes;
          if (bytes == null || bytes.isEmpty) throw StateError('文件不可读取');
          if (token.isCancelled) break;
          localPath = await _writeBytesToCache(source.name, bytes);
        }
        if (token.isCancelled) break;
        final folder = source.folder == '.' ? '' : source.folder;
        final directoryId = await directoryFor(folder);
        if (token.isCancelled) break;
        final beforeFailures = failures.length;
        bool duplicate = false;
        final book = await service.importBook(
          localPath, directoryId: directoryId, fileUri: uri, failureSink: failures,
          importBatchId: batchId,
          cancelToken: token,
          onProgress: (progress) => duplicate = progress.duplicates > 0,
        );
        if (book == null) {
          if (token.isCancelled && beforeFailures == failures.length) break;
          if (beforeFailures == failures.length) {
            failures.add(importer.FailedFile(filePath: displayPath, reason: '没有导入此文件'));
          }
        } else if (duplicate) {
          duplicates++;
        } else {
          succeeded++;
        }
      } catch (e) {
        failures.add(importer.FailedFile(filePath: displayPath, reason: '$e'));
      }
      processed++;
    }
    return importer.BatchImportResult(
      total: total, succeeded: succeeded, failed: failures.length,
      duplicates: duplicates, failedFiles: failures,
    );
  }

  Future<String?> _pickDirectory() async {
    if (Platform.isAndroid || Theme.of(context).platform == TargetPlatform.android) {
      try {
        // A null SAF result is an explicit cancellation, not a fallback signal.
        return await _safChannel.invokeMethod<String>('pickDirectory');
      } on MissingPluginException {
        if (!mounted) return null;
      }
    }
    return FilePicker.getDirectoryPath();
  }

  Future<List<_Source>> _listSafSources(
    String uri, importer.CancelToken token, List<importer.FailedFile> failures,
  ) async {
    _safListingUri = uri;
    List<Object?>? files;
    try {
      files = await _safChannel.invokeMethod<List<Object?>>('listFiles', uri);
    } on PlatformException catch (e) {
      if (token.isCancelled && e.code == 'LIST_CANCELLED') return [];
      if (e.code != 'LIST_PARTIAL' || e.details is! Map) rethrow;
      final details = e.details as Map;
      files = details['files'] as List<Object?>?;
      for (final error in (details['failures'] as List? ?? []).whereType<Map>()) {
        failures.add(importer.FailedFile(
          filePath: error['path'] as String? ?? uri,
          reason: '${error['code']}: ${error['message']}',
        ));
      }
    } finally {
      _safListingUri = null;
    }
    return [
      for (final file in (files ?? []).whereType<Map>())
        if (file['uri'] is String && file['name'] is String &&
            PlatformPath.supportedExtensions.contains(p.extension(file['name'] as String).toLowerCase().replaceFirst('.', '')))
          (path: file['uri'] as String, name: file['name'] as String, folder: file['path'] as String? ?? '', pickedFile: null),
    ];
  }

  Future<String?> _showCategoryNameDialog() {
    String name = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) {
        void confirm() => Navigator.of(ctx).pop(name.trim().isEmpty ? '新目录' : name.trim());
        return AlertDialog(
          title: const Text('导入目录'),
          content: TextField(
            autofocus: true,
            decoration: const InputDecoration(labelText: '当前位置下的目录名称', hintText: '新目录'),
            onChanged: (value) => name = value,
            onSubmitted: (_) => confirm(),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
            FilledButton(onPressed: confirm, child: const Text('确认导入')),
          ],
        );
      },
    );
  }

  /// 弹窗展示导入失败文件的明细（按原因分组，长按复制路径）。
  void _showFailedFilesDetail(
    NavigatorState navigator,
    List<importer.FailedFile> failedFiles,
  ) {
    // 按原因分组
    final groups = <String, List<importer.FailedFile>>{};
    for (final f in failedFiles) {
      groups.putIfAbsent(f.reason, () => []).add(f);
    }
    final reasons = groups.keys.toList();

    showDialog<void>(
      context: navigator.overlay!.context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return AlertDialog(
          title: Text('导入失败明细（${failedFiles.length} 个）'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: reasons.length,
              itemBuilder: (context, gi) {
                final reason = reasons[gi];
                final files = groups[reason]!;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 4),
                      child: Text(
                        '$reason（${files.length}）',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                    for (final f in files)
                      GestureDetector(
                        onLongPress: () {
                          Clipboard.setData(ClipboardData(text: f.filePath));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('已复制路径'),
                              duration: Duration(seconds: 1),
                            ),
                          );
                        },
                        child: ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                          title: Text(
                            p.basename(f.filePath),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                          subtitle: Text(
                            f.filePath,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                final allPaths = failedFiles.map((f) => f.filePath).join('\n');
                Clipboard.setData(ClipboardData(text: allPaths));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('已复制全部路径'),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
              child: const Text('复制全部路径'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('关闭'),
            ),
          ],
        );
      },
    );
  }

  /// 将文件字节写入应用沙盒持久目录（documents，不会被系统自动清理）
  Future<String> _writeBytesToCache(String name, Uint8List bytes) async {
    final docsDir = await getApplicationDocumentsDirectory();
    final importsDir = Directory(p.join(docsDir.path, 'imports'));
    if (!await importsDir.exists()) {
      await importsDir.create(recursive: true);
    }
    // 用时间戳+名称 hash 避免冲突，保留原始扩展名
    final ext = p.extension(name);
    final base = p.basenameWithoutExtension(name);
    final ts = DateTime.now().millisecondsSinceEpoch;
    final safeBase = base.replaceAll(RegExp(r'[^\w\-\.]'), '_');
    final fileName = '${safeBase}_$ts$ext';
    final file = File(p.join(importsDir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

}
