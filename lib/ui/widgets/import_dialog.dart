import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/importer/importer.dart' as importer;
import '../../core/library_service.dart';
import '../../core/platform/platform_path.dart';
import '../../core/scanner/file_scanner.dart';
import '../../l10n/app_localizations.dart';
import '../../state/library_state.dart';
import '../../state/settings_state.dart';

class ImportDialog extends ConsumerStatefulWidget {
  final String? initialBookshelfId;
  final String? targetDirectoryId;

  const ImportDialog({super.key, this.initialBookshelfId, this.targetDirectoryId});

  @override
  ConsumerState<ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends ConsumerState<ImportDialog> {
  bool _isImporting = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return AlertDialog(
      title: Text(l10n.importTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildOption(
            context,
            theme,
            icon: Icons.add,
            title: l10n.bookshelfImportButton,
            subtitle: 'epub / pdf / txt / mobi / azw3 / fb2',
            onTap: _isImporting ? null : _importFiles,
          ),
          const SizedBox(height: 8),
          _buildOption(
            context,
            theme,
            icon: Icons.folder_open_outlined,
            title: l10n.importDirectory,
            subtitle: '选择文件夹后批量导入其中的电子书',
            onTap: _isImporting ? null : _importDirectory,
          ),
          const SizedBox(height: 8),
          _buildOption(
            context,
            theme,
            icon: Icons.auto_awesome_outlined,
            title: l10n.scanStarted,
            subtitle: '扫描已设置的监视目录',
            onTap: _isImporting ? null : _autoImport,
          ),
          if (_isImporting) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isImporting ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.importCancel),
        ),
      ],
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
            color: theme.colorScheme.outline.withOpacity(0.2),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: theme.colorScheme.primary.withOpacity(0.08),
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
                      color: theme.colorScheme.onSurface.withOpacity(0.5),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: theme.colorScheme.onSurface.withOpacity(0.3),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _importFiles() async {
    final l10n = context.l10n;
    setState(() => _isImporting = true);
    try {
      // 等待 LibraryService 初始化完成（首次启动可能未就绪）。
      // 关键：服务初始化异步进行，build() 可能尚未完成；这里 await future
      // 真正等到服务就绪。最多给 10s 宽限。
      LibraryService? service;
      try {
        service = await ref
            .read(libraryServiceProvider.future)
            .timeout(const Duration(seconds: 10));
      } on TimeoutException {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('书库初始化超时，请稍后重试'),
              duration: Duration(seconds: 3),
            ),
          );
        }
        return;
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('书库初始化失败: $e'),
              duration: Duration(seconds: 3),
            ),
          );
        }
        return;
      }

      if (service == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.errorLoadLibrary)),
          );
        }
        return;
      }

      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'epub', 'pdf', 'mobi', 'azw3', 'azw', 'txt', 'fb2',
          'djvu', 'cbr', 'cbz', 'cb7', 'cbt',
        ],
        allowMultiple: true,
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        if (mounted) setState(() => _isImporting = false);
        return;
      }

      int imported = 0;
      int skipped = 0;
      final importErrors = <String>[];
      for (final file in result.files) {
        if (file.path == null && (file.bytes == null || file.bytes!.isEmpty)) {
          skipped++;
          continue;
        }
        // 优先使用 path；如果 path 不可用但有 bytes，写入沙盒后导入
        String? localPath;
        if (file.path != null) {
          try {
            localPath = await PlatformPath.toLocalPath(file.path!);
          } catch (_) {
            localPath = null;
          }
        }
        // 如果 path 解析后是 content://，尝试 SAF 缓存；失败则用 bytes
        if (localPath == null || localPath.startsWith('content://')) {
          // 先尝试 bytes
          if (file.bytes != null && file.bytes!.isNotEmpty) {
            localPath = await _writeBytesToCache(file.name, file.bytes!);
          } else {
            localPath = null;
          }
        } else {
          // localPath 不以 content:// 开头，但仍可能不存在（FilePicker 缓存已清理）
          final f = File(localPath);
          if (!await f.exists()) {
            // 文件不存在，尝试用 bytes fallback
            if (file.bytes != null && file.bytes!.isNotEmpty) {
              localPath = await _writeBytesToCache(file.name, file.bytes!);
            } else {
              localPath = null;
            }
          }
        }
        if (localPath == null) {
          skipped++;
          continue;
        }
        try {
          final book = await ref
              .read(libraryServiceProvider.notifier)
              .importBook(localPath, bookshelfId: widget.initialBookshelfId);
          if (book != null) {
            imported++;
          } else {
            skipped++;
            importErrors.add('${file.name}: 导入返回 null');
          }
        } catch (e) {
          skipped++;
          importErrors.add('${file.name}: $e');
        }
      }
      if (mounted) {
        ref.invalidate(allBooksProvider);
        ref.invalidate(recentBooksProvider);
        if (imported > 0) {
          // 导入成功：只显示成功数量，不提及"跳过"避免用户困惑
          String msg = '${l10n.importSuccess} ($imported)';
          if (importErrors.isNotEmpty && skipped > 0) {
            // 有部分失败时才提及
            msg = '已导入 $imported 本';
            if (skipped > 0) {
              msg += '，$skipped 个文件失败';
            }
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(msg),
              duration: const Duration(seconds: 2),
            ),
          );
        } else if (skipped > 0) {
          // 全部失败
          String msg = '已跳过 $skipped 个文件（请选择 epub/pdf/txt 等电子书格式）';
          if (importErrors.isNotEmpty) {
            msg = '${importErrors.first}';
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(msg),
              duration: const Duration(seconds: 4),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.importFailed)),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${l10n.importFailed}: $e'),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isImporting = false);
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _importDirectory() async {
    final l10n = context.l10n;

    // 等待 LibraryService 初始化完成
    LibraryService? service;
    try {
      service = await ref
          .read(libraryServiceProvider.future)
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('书库初始化超时，请稍后重试'),
            duration: Duration(seconds: 3),
          ),
        );
      }
      return;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('书库初始化失败: $e'),
            duration: Duration(seconds: 3),
          ),
        );
      }
      return;
    }

    if (service == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.errorLoadLibrary)),
        );
      }
      return;
    }

    // 优先使用 SAF 目录选择器
    String? dirPath = await _pickDirectorySaf();
    dirPath ??= await FilePicker.getDirectoryPath();
    if (dirPath == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('未选择文件夹')),
        );
      }
      return;
    }

    // 默认分类名留空，由用户输入；不再使用存储目录名
    const defaultCategoryName = '';

    // 显示分类名称确认对话框
    final confirmedName = await _showCategoryNameDialog(
      defaultName: defaultCategoryName,
    );

    if (confirmedName == null) {
      // 用户取消了
      return;
    }

    // 关闭选择对话框，显示进度对话框
    final isSaf = PlatformPath.isContentUri(dirPath);
    final safeDirPath = dirPath;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final LibraryService svc = service;

    // 创建根目录和书架
    String rootDirId;
    String? targetBookshelfId;
    try {
      // 1. 查找或创建根目录
      final existingDirs = await svc.getRootDirectories();
      final matchingDir = existingDirs.where((d) => d.name == confirmedName).toList();
      if (matchingDir.isNotEmpty) {
        rootDirId = matchingDir.first.id;
      } else {
        final dir = await svc.createDirectory(confirmedName);
        rootDirId = dir.id;
      }

      // 2. 查找或创建根书架（关联到根目录）
      targetBookshelfId = await _findOrCreateBookshelf(svc, confirmedName, rootDirId);
    } catch (_) {
      // 创建失败时不再继续
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('创建目录失败，请重试')),
        );
      }
      return;
    }

    // 存储所有创建的目录ID（用于展开）
    final Map<String, String> createdDirIds = {'': rootDirId};
    final Map<String, String> createdShelfIds = {'': targetBookshelfId};

    _showImportProgressDialog(
      title: '正在导入目录…',
      navigator: navigator,
      messenger: messenger,
      importTask: (onProgress, cancelToken) async {
        if (isSaf) {
          return _importSafDirectoryHierarchy(
            svc, safeDirPath, confirmedName,
            rootDirId, targetBookshelfId!,
            createdDirIds, createdShelfIds,
            onProgress, cancelToken,
          );
        } else {
          return _importLocalDirectoryHierarchy(
            svc, safeDirPath, confirmedName,
            rootDirId, targetBookshelfId!,
            createdDirIds, createdShelfIds,
            onProgress, cancelToken,
          );
        }
      },
      onDone: () {
        ref.invalidate(allBooksProvider);
        ref.invalidate(recentBooksProvider);
        ref.invalidate(bookshelfListProvider);
        ref.invalidate(rootDirectoriesProvider);
        ref.invalidate(unclassifiedBooksProvider);
        ref.invalidate(classifiedBookIdsProvider);
        // 展开所有创建的目录
        for (final dirId in createdDirIds.values) {
          ref.invalidate(directoryBooksProvider(dirId));
          ref.read(rootDirectoryExpandedProvider.notifier).toggle(dirId);
        }
        if (mounted) {
          Navigator.of(context).pop();
        }
      },
    );
  }

  /// 查找或创建同名书架
  Future<String> _findOrCreateBookshelf(LibraryService svc, String name, String dirId) async {
    final existingShelves = await svc.getBookshelves(directoryId: dirId);
    final matching = existingShelves.where((s) => s.name == name).toList();
    if (matching.isNotEmpty) return matching.first.id;
    final shelf = await svc.createBookshelf(name, directoryId: dirId);
    return shelf.id;
  }

  /// 非SAF路径的层级导入：扫描本地目录，按子目录分组并创建层级
  Future<importer.BatchImportResult> _importLocalDirectoryHierarchy(
    LibraryService svc, String dirPath, String rootName,
    String rootDirId, String rootShelfId,
    Map<String, String> dirIds, Map<String, String> shelfIds,
    importer.ImportProgressCallback? onProgress,
    importer.CancelToken? cancelToken,
  ) async {
    // 1. 扫描所有文件
    final allFiles = await svc.scanDirectory(dirPath, maxDepth: 5);
    if (allFiles.isEmpty) {
      return const importer.BatchImportResult(total: 0, succeeded: 0, failed: 0, duplicates: 0);
    }

    // 2. 按子目录分组：key = 相对目录路径（空字符串=根目录）
    final Map<String, List<FileDiscoveryResult>> groups = {};
    for (final f in allFiles) {
      if (cancelToken?.isCancelled == true) break;
      final relative = p.relative(f.filePath, from: dirPath);
      final parts = relative.replaceAll('\\', '/').split('/');
      final subDir = parts.length > 1 ? parts.sublist(0, parts.length - 1).join('/') : '';
      groups.putIfAbsent(subDir, () => []).add(f);
    }

    // 3. 提取所有中间目录路径（解决只含子目录不含文件的中间层级丢失问题）
    final allDirPaths = <String>{};
    for (final key in groups.keys) {
      if (key.isEmpty) continue;
      final parts = key.split('/');
      for (int i = 1; i <= parts.length; i++) {
        allDirPaths.add(parts.sublist(0, i).join('/'));
      }
    }

    // 4. 按路径深度排序（父目录先创建）
    final sortedDirPaths = allDirPaths.toList()..sort((a, b) => a.length.compareTo(b.length));

    // 5. 为每个子目录创建分级目录和书架
    for (final key in sortedDirPaths) {
      if (cancelToken?.isCancelled == true) break;

      // 获取目录名和父目录
      final parts = key.split('/');
      final dirName = parts.last;
      final parentKey = parts.sublist(0, parts.length - 1).join('/');
      final parentDirId = dirIds[parentKey] ?? rootDirId;

      // 创建子目录（如果尚未创建）
      if (!dirIds.containsKey(key)) {
        final childDir = await svc.createDirectory(dirName, parentId: parentDirId);
        dirIds[key] = childDir.id;
        final childShelfId = await _findOrCreateBookshelf(svc, dirName, childDir.id);
        shelfIds[key] = childShelfId;
      }

      // 导入该子目录的文件
      if (groups.containsKey(key) && groups[key]!.isNotEmpty) {
        await svc.importBatch(
          groups[key]!,
          bookshelfId: shelfIds[key]!,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
      }
    }

    // 6. 导入根目录文件
    int succeeded = 0;
    if (groups['']?.isNotEmpty ?? false) {
      final result = await svc.importBatch(
        groups['']!,
        bookshelfId: rootShelfId,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
      succeeded = result.succeeded;
    }

    return importer.BatchImportResult(
      total: allFiles.length,
      succeeded: succeeded,
      failed: 0,
      duplicates: 0,
    );
  }

  /// SAF路径的层级导入
  Future<importer.BatchImportResult> _importSafDirectoryHierarchy(
    LibraryService svc, String safUri, String rootName,
    String rootDirId, String rootShelfId,
    Map<String, String> dirIds, Map<String, String> shelfIds,
    importer.ImportProgressCallback? onProgress,
    importer.CancelToken? cancelToken,
  ) async {
    List? files;
    try {
      const channel = MethodChannel('com.example.yunji/saf');
      files = await channel.invokeMethod<List>('listFiles', safUri);
    } catch (e) {
      return const importer.BatchImportResult(total: 0, succeeded: 0, failed: 0, duplicates: 0);
    }

    if (files == null || files.isEmpty) {
      return const importer.BatchImportResult(total: 0, succeeded: 0, failed: 0, duplicates: 0);
    }

    // 按路径分组
    final Map<String, List<Map<String, String>>> groups = {};
    for (final fileMap in files) {
      if (fileMap is! Map) continue;
      final uri = fileMap['uri'] as String?;
      final name = fileMap['name'] as String? ?? '';
      final path = fileMap['path'] as String? ?? '';
      if (uri == null || name.isEmpty) continue;

      final ext = name.contains('.')
          ? name.substring(name.lastIndexOf('.') + 1).toLowerCase()
          : '';
      if (!PlatformPath.supportedExtensions.contains(ext)) continue;

      groups.putIfAbsent(path, () => []).add({'uri': uri, 'name': name, 'path': path});
    }

    if (groups.isEmpty) {
      return const importer.BatchImportResult(total: 0, succeeded: 0, failed: 0, duplicates: 0);
    }

    // 提取所有中间目录路径（解决只含子目录不含文件的中间层级丢失问题）
    final allDirPaths = <String>{};
    for (final key in groups.keys) {
      if (key.isEmpty) continue;
      final parts = key.split('/');
      for (int i = 1; i <= parts.length; i++) {
        allDirPaths.add(parts.sublist(0, i).join('/'));
      }
    }

    // 按路径深度排序
    final sortedDirPaths = allDirPaths.toList()..sort((a, b) => a.length.compareTo(b.length));

    int totalFiles = 0;
    int succeeded = 0;
    int failed = 0;

    // 先创建所有目录层级（确保父目录先于子目录创建）
    for (final key in sortedDirPaths) {
      if (cancelToken?.isCancelled == true) break;
      if (key.isEmpty) continue;

      final parts = key.split('/');
      final dirName = parts.last;
      final parentKey = parts.sublist(0, parts.length - 1).join('/');
      final parentDirId = dirIds[parentKey] ?? rootDirId;

      if (!dirIds.containsKey(key)) {
        final childDir = await svc.createDirectory(dirName, parentId: parentDirId);
        dirIds[key] = childDir.id;
        final childShelfId = await _findOrCreateBookshelf(svc, dirName, childDir.id);
        shelfIds[key] = childShelfId;
      }
    }

    // 再导入文件（按目录分组）
    for (final key in groups.keys) {
      if (cancelToken?.isCancelled == true) break;

      final importShelfId = key.isEmpty ? rootShelfId : shelfIds[key]!;
      final batchFiles = groups[key]!;
      for (final f in batchFiles) {
        totalFiles++;
        if (cancelToken?.isCancelled == true) break;

        onProgress?.call(importer.ImportProgress(
          total: groups.values.fold(0, (s, l) => s + l.length),
          completed: totalFiles - 1,
          succeeded: succeeded,
          failed: failed,
          duplicates: 0,
          currentFile: f['name'],
        ));

        try {
          var localPath = await PlatformPath.toLocalPath(f['uri']!);
          if (localPath.startsWith('content://')) {
            localPath = f['uri']!;
          }
          final book = await svc.importBook(localPath, bookshelfId: importShelfId);
          if (book != null) {
            succeeded++;
          } else {
            failed++;
          }
        } catch (e) {
          failed++;
        }
      }
    }

    onProgress?.call(importer.ImportProgress(
      total: totalFiles, completed: totalFiles, succeeded: succeeded, failed: failed, duplicates: 0,
      currentFile: null,
    ));

    return importer.BatchImportResult(
      total: totalFiles,
      succeeded: succeeded,
      failed: failed,
      duplicates: 0,
    );
  }

  /// 从目录路径中提取目录名称
  String _extractDirectoryName(String dirPath) {
    // SAF content:// URI 的处理
    if (PlatformPath.isContentUri(dirPath)) {
      // 尝试从 URI 的最后一段提取名称
      final segments = dirPath.split('/');
      final lastSegment = segments.where((s) => s.isNotEmpty).lastOrNull ?? '';
      if (lastSegment.isNotEmpty) {
        return Uri.decodeComponent(lastSegment);
      }
      return '导入目录';
    }
    // 本地文件路径
    final normalized = dirPath.replaceAll('\\', '/');
    final parts = normalized.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.isNotEmpty) {
      return parts.last;
    }
    return '导入目录';
  }

  /// 显示分类名称确认对话框，返回用户确认的名称（null = 取消）
  Future<String?> _showCategoryNameDialog({
    required String defaultName,
  }) async {
    final controller = TextEditingController(text: defaultName);
    final theme = Theme.of(context);
    String? result;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('导入目录'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '将目录中的书籍导入到以下分类：',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.7),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: '分类名称',
                  hintText: defaultName.isEmpty
                      ? '请输入分类名称'
                      : '输入分类名称',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    onPressed: () => controller.clear(),
                  ),
                ),
                onSubmitted: (value) {
                  final trimmed = value.trim();
                  // 空输入回退到"新分类"，避免再回退到存储目录名
                  result = trimmed.isEmpty
                      ? (defaultName.isEmpty ? '新分类' : defaultName)
                      : trimmed;
                  Navigator.of(ctx).pop();
                },
              ),
              const SizedBox(height: 8),
              Text(
                '请输入分类名称（不再自动使用存储目录名）',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.4),
                  fontSize: 11,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final value = controller.text.trim();
                // 空输入回退到"新分类"
                result = value.isEmpty
                    ? (defaultName.isEmpty ? '新分类' : defaultName)
                    : value;
                Navigator.of(ctx).pop();
              },
              child: const Text('确认导入'),
            ),
          ],
        );
      },
    );

    return result;
  }

  /// 通过 SAF MethodChannel 列出目录中的文件并逐个导入。
  ///
  /// 注意：直接对目录 URI 调用 importBook 会被扩展名过滤拦截（"Unsupported format"），
  /// 所以必须先 listFiles 拿到子文件 URI 列表再逐个 importBook。
  /// 使用 LibraryService 单例而非 ref，避免 widget dispose 后访问 ref 崩溃。
  Future<importer.BatchImportResult> _importSafDirectory(
    LibraryService service,
    String safUri,
    String? bookshelfId,
    importer.ImportProgressCallback? onProgress,
    importer.CancelToken? cancelToken,
  ) async {
    List? files;
    try {
      const channel = MethodChannel('com.example.yunji/saf');
      files = await channel.invokeMethod<List>('listFiles', safUri);
    } catch (e) {
      // ignore: avoid_print
      print('SAF listFiles failed: $e');
      return const importer.BatchImportResult(total: 0, succeeded: 0, failed: 0, duplicates: 0);
    }

    if (files == null || files.isEmpty) {
      return const importer.BatchImportResult(total: 0, succeeded: 0, failed: 0, duplicates: 0);
    }

    // 过滤有效文件
    final validFiles = <Map<String, String>>[];
    for (final fileMap in files) {
      if (fileMap is! Map) continue;
      final uri = fileMap['uri'] as String?;
      final name = fileMap['name'] as String? ?? '';
      if (uri == null || name.isEmpty) continue;

      final ext = name.contains('.')
          ? name.substring(name.lastIndexOf('.') + 1).toLowerCase()
          : '';
      if (!PlatformPath.supportedExtensions.contains(ext)) continue;

      validFiles.add({'uri': uri, 'name': name});
    }

    if (validFiles.isEmpty) {
      return const importer.BatchImportResult(total: 0, succeeded: 0, failed: 0, duplicates: 0);
    }

    final total = validFiles.length;
    int succeeded = 0;
    int failed = 0;
    int duplicates = 0;

    onProgress?.call(importer.ImportProgress(
      total: total, completed: 0, succeeded: 0, failed: 0, duplicates: 0,
      currentFile: '准备导入…',
    ));

    for (int i = 0; i < validFiles.length; i++) {
      if (cancelToken?.isCancelled == true) break;
      final f = validFiles[i];
      final uri = f['uri']!;
      final name = f['name']!;

      onProgress?.call(importer.ImportProgress(
        total: total,
        completed: i,
        succeeded: succeeded,
        failed: failed,
        duplicates: duplicates,
        currentFile: name,
      ));

      try {
        // 必须先把 content:// URI 缓存到本地路径，
        // 否则 importSingleFile 内部 computeFileHash 用 io.File.open() 读 content:// 会失败
        var localPath = await PlatformPath.toLocalPath(uri);
        // toLocalPath 失败时 fallback 使用原 URI（底层 importBook 也会再尝试）
        if (localPath.startsWith('content://')) {
          localPath = uri;
        }
        final book = await service.importBook(localPath, bookshelfId: bookshelfId);
        if (book != null) {
          succeeded++;
        } else {
          failed++;
        }
      } catch (e) {
        failed++;
        // ignore: avoid_print
        print('Import failed for $name: $e');
      }
    }

    onProgress?.call(importer.ImportProgress(
      total: total, completed: total, succeeded: succeeded, failed: failed, duplicates: duplicates,
      currentFile: null,
    ));

    return importer.BatchImportResult(
      total: total,
      succeeded: succeeded,
      failed: failed,
      duplicates: duplicates,
    );
  }

  /// 显示导入进度对话框，支持实时进度更新和取消
  void _showImportProgressDialog({
    required String title,
    NavigatorState? navigator,
    ScaffoldMessengerState? messenger,
    required Future<importer.BatchImportResult> Function(importer.ImportProgressCallback onProgress, importer.CancelToken cancelToken) importTask,
    VoidCallback? onDone,
  }) {
    final progressNotifier = ValueNotifier<importer.ImportProgress?>(
      const importer.ImportProgress(total: 0, completed: 0, succeeded: 0, failed: 0, duplicates: 0),
    );
    final cancelToken = importer.CancelToken();
    bool isCancelled = false;
    // 使用可变容器，_runImportWithProgress 和 .then 回调共享同一引用
    final notifierDisposed = _MutableBool(false);

    // 使用传入的 navigator（目录导入场景）或当前 context 的 navigator（其他场景）
    final nav = navigator ?? Navigator.of(context);
    final msg = messenger ?? ScaffoldMessenger.of(context);

    showDialog(
      context: nav.overlay!.context,
      barrierDismissible: false,
      builder: (ctx) {
        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: Text(title),
            content: ValueListenableBuilder<importer.ImportProgress?>(
              valueListenable: progressNotifier,
              builder: (context, progress, _) {
                if (progress == null || progress.total == 0) {
                  return const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(height: 16),
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('正在扫描文件…'),
                    ],
                  );
                }
                final pct = (progress.percentage * 100).toStringAsFixed(0);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (progress.currentFile != null) ...[
                      Text(
                        progress.currentFile!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                    ],
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress.total > 0 ? progress.percentage : null,
                        minHeight: 6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '$pct%  (${progress.completed}/${progress.total})',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _statChip('成功', progress.succeeded, Colors.green),
                        _statChip('失败', progress.failed, Colors.red),
                        _statChip('重复', progress.duplicates, Colors.orange),
                      ],
                    ),
                  ],
                );
              },
            ),
            actions: [
              TextButton(
                onPressed: () {
                  cancelToken.cancel();
                  isCancelled = true;
                  Navigator.of(ctx).pop();
                },
                child: const Text('取消导入'),
              ),
            ],
          ),
        );
      },
    ).then((_) {
      notifierDisposed.value = true;
      progressNotifier.dispose();
    });

    // 延迟启动导入任务，确保对话框已渲染
    Future.delayed(const Duration(milliseconds: 100), () {
      _runImportWithProgress(importTask, progressNotifier, cancelToken, isCancelled, notifierDisposed, onDone, nav, msg);
    });
  }

  Future<void> _runImportWithProgress(
    Future<importer.BatchImportResult> Function(importer.ImportProgressCallback, importer.CancelToken) importTask,
    ValueNotifier<importer.ImportProgress?> progressNotifier,
    importer.CancelToken cancelToken,
    bool isCancelled,
    _MutableBool notifierDisposed,
    VoidCallback? onDone,
    NavigatorState navigator,
    ScaffoldMessengerState messenger,
  ) async {
    try {
      final result = await importTask((progress) {
        // 防止 progressNotifier 被 dispose 后写入导致崩溃
        if (!notifierDisposed.value) {
          progressNotifier.value = progress;
        }
      }, cancelToken);

      // 关闭进度对话框（使用预先捕获的 navigator，不依赖 mounted）
      if (navigator.canPop()) {
        navigator.pop();
      }
      onDone?.call();

      // 有失败明细时：在 SnackBar 末尾提示，并提供一个「查看详情」按钮
      // 展示前若干条失败文件及其原因。
      final failedDetails = result.failedFiles;
      final summary = '导入完成: ${result.succeeded} 成功, '
          '${result.failed} 失败, ${result.duplicates} 重复';
      if (failedDetails.isEmpty) {
        messenger.showSnackBar(
          SnackBar(content: Text(summary), duration: const Duration(seconds: 3)),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(
            content: Text('$summary\n'
                '失败 ${failedDetails.length} 个文件'),
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: '查看详情',
              onPressed: () => _showFailedFilesDetail(
                navigator,
                failedDetails,
              ),
            ),
          ),
        );
      }
    } catch (e) {
      if (navigator.canPop()) {
        navigator.pop();
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text('导入失败: $e'),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  /// 弹窗展示导入失败文件的明细（路径 + 原因）。
  void _showFailedFilesDetail(
    NavigatorState navigator,
    List<importer.FailedFile> failedFiles,
  ) {
    showDialog<void>(
      context: navigator.overlay!.context,
      builder: (ctx) {
        // 限制展示条数，避免超长列表卡顿
        const maxShown = 50;
        final shown = failedFiles.take(maxShown).toList();
        return AlertDialog(
          title: const Text('导入失败明细'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: shown.length,
              itemBuilder: (context, index) {
                final f = shown[index];
                return ListTile(
                  dense: true,
                  title: Text(
                    p.basename(f.filePath),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                  subtitle: Text(
                    f.reason,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                );
              },
            ),
          ),
          actions: [
            if (failedFiles.length > maxShown)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  '仅显示前 $maxShown 条，共 ${failedFiles.length} 条',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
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

  Widget _statChip(String label, int count, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 4),
        Text(
          '$label: $count',
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ],
    );
  }

  Future<void> _autoImport() async {
    final l10n = context.l10n;

    // 等待 LibraryService 初始化完成
    LibraryService? service;
    try {
      service = await ref
          .read(libraryServiceProvider.future)
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('书库初始化超时，请稍后重试'),
            duration: Duration(seconds: 3),
          ),
        );
      }
      return;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('书库初始化失败: $e'),
            duration: Duration(seconds: 3),
          ),
        );
      }
      return;
    }

    if (service == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.errorLoadLibrary)),
        );
      }
      return;
    }

    // 关闭选择对话框，显示进度对话框
    // 在 pop 之前捕获所有需要的引用，防止 State 被 dispose 后无法访问
    final bookshelfId = widget.initialBookshelfId;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // service 已通过 null 检查，捕获为非空局部变量
    final LibraryService svc = service;

    // 不提前 pop import dialog！保持 mounted/ref 有效，
    // 等 onDone 执行完 ref.invalidate 后再 pop
    _showImportProgressDialog(
      title: '正在自动扫描导入…',
      navigator: navigator,
      messenger: messenger,
      importTask: (onProgress, cancelToken) {
        return svc.autoImport(bookshelfId: bookshelfId, onProgress: onProgress, cancelToken: cancelToken);
      },
      onDone: () {
        ref.invalidate(allBooksProvider);
        ref.invalidate(recentBooksProvider);
        if (mounted) {
          Navigator.of(context).pop();
        }
      },
    );
  }

  /// 将文件字节写入应用沙盒缓存目录
  Future<String> _writeBytesToCache(String name, Uint8List bytes) async {
    final cacheDir = await getApplicationCacheDirectory();
    final importsDir = Directory(p.join(cacheDir.path, 'imports'));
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

  /// 通过自定义 MethodChannel 调起 SAF 目录选择器
  /// 返回用户选中的 tree URI（content://）或 null（取消）
  Future<String?> _pickDirectorySaf() async {
    try {
      const channel = MethodChannel('com.example.yunji/saf');
      final String? uri = await channel.invokeMethod<String>('pickDirectory');
      return uri;
    } catch (_) {
      return null;
    }
  }
}

/// 可变布尔容器，用于跨闭包共享同一布尔引用（避免按值拷贝问题）
final class _MutableBool {
  _MutableBool(this.value);
  bool value;
}
