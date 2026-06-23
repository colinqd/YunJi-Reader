import 'dart:async';
import 'dart:io' as io;
import 'dart:io' show Platform;

import 'package:path/path.dart' as p;
import 'package:logging/logging.dart';

import 'file_scanner.dart';
import '../platform/platform_path.dart';

final _logger = Logger('WindowsScanner');

final class WindowsFileScanner extends BaseFileScanner {
  // 持有订阅以防止被 GC，并保留 Stream 引用以便关闭
  final List<StreamSubscription<io.FileSystemEvent>> _watchers = [];

  WindowsFileScanner(super.db);

  // ============================================================
  // Windows 常见目录扫描
  // ============================================================

  @override
  Future<List<FileDiscoveryResult>> scanCommonDirectories() async {
    final allResults = <FileDiscoveryResult>[];
    final user = _currentUser();
    final drives = <String>[];
    if (user.isNotEmpty) {
      drives.addAll(['C:', 'D:', 'E:']);
    } else {
      drives.addAll(['C:']);
    }

    final commonDirs = <String>[
      _expandEnv(r'%USERPROFILE%\Downloads'),
      _expandEnv(r'%USERPROFILE%\Documents'),
      _expandEnv(r'%USERPROFILE%\Desktop'),
      _expandEnv(r'%USERPROFILE%\Books'),
    ];

    // 额外检查可能的 C: 盘用户目录（仅在已知用户名时）
    final homeDirNames = ['Downloads', 'Documents', 'Desktop', 'Books'];
    for (final drive in drives) {
      for (final sub in homeDirNames) {
        final path = '$drive\\Users\\$user\\$sub';
        if (!commonDirs.contains(path)) {
          commonDirs.add(path);
        }
      }
      for (final sub in homeDirNames) {
        final path = '$drive\\$sub';
        if (!commonDirs.contains(path)) {
          commonDirs.add(path);
        }
      }
    }

    final seen = <String>{};
    for (final dirPath in commonDirs) {
      final normalized = PlatformPath.normalize(dirPath);
      if (seen.contains(normalized)) continue;
      seen.add(normalized);

      try {
        final dir = io.Directory(normalized);
        if (await dir.exists()) {
          _logger.info('Scanning Windows dir: $normalized');
          final results = await scanDirectory(normalized);
          allResults.addAll(results);
        }
      } catch (e) {
        _logger.fine('Skip Windows dir $normalized: $e');
      }
    }

    return allResults;
  }

  // ============================================================
  // 目录监视（Windows FileSystemWatcher）
  // ============================================================

  Future<void> startDirectoryWatch(List<String> watchPaths) async {
    for (final wp in watchPaths) {
      final normalizedPath = PlatformPath.normalize(wp);
      final dir = io.Directory(normalizedPath);

      try {
        if (!await dir.exists()) {
          _logger.fine('Watch directory not found: $normalizedPath');
          continue;
        }
      } catch (_) {
        continue;
      }

      try {
        final subscription = dir.watch(recursive: true).listen(
          (io.FileSystemEvent event) => _onFileSystemEvent(event),
          onError: (error) {
            _logger.warning('Watcher error on $normalizedPath: $error');
          },
          cancelOnError: false,
        );
        _watchers.add(subscription);
        _logger.info('Started watching: $normalizedPath');
      } catch (e) {
        _logger.warning('Failed to watch $normalizedPath: $e');
      }
    }
  }

  void _onFileSystemEvent(io.FileSystemEvent event) async {
    if (event.type != io.FileSystemEvent.create) return;

    final path = event.path;
    final ext = p.extension(path).replaceAll('.', '').toLowerCase();

    if (!supportedExtensions.contains(ext)) return;

    // 延迟 2 秒等待文件写入完成
    await Future.delayed(const Duration(seconds: 2));

    try {
      final file = io.File(path);
      if (!await file.exists()) return;

      final hash = await computeFileHash(path);
      if (hash == null) return;

      final existing = await db.getBookByHash(hash);
      if (existing != null) {
        _logger.fine('Already imported, skipping: $path');
        return;
      }

      final stat = await file.stat();
      final result = FileDiscoveryResult(
        filePath: path,
        fileSize: stat.size,
        extension: ext,
        modifiedAt: stat.modified,
        cachedHash: hash,
      );

      _logger.info('New file discovered via watcher: $path');
      _onNewFileDiscovered?.call(result);
    } catch (e) {
      _logger.warning('Error processing watch event: $e');
    }
  }

  void Function(FileDiscoveryResult)? _onNewFileDiscovered;

  void setOnNewFileDiscovered(void Function(FileDiscoveryResult) callback) {
    _onNewFileDiscovered = callback;
  }

  void stopAllWatchers() {
    for (final subscription in _watchers) {
      try {
        subscription.cancel();
      } catch (_) {}
    }
    _watchers.clear();
    _logger.info('All watchers stopped');
  }

  // ============================================================
  // Windows 特殊目录扫描
  // ============================================================

  Future<List<FileDiscoveryResult>> scanUserLibraries({
    bool includeDownloads = true,
    bool includeDocuments = true,
    bool includeDesktop = false,
    bool includeBooks = true,
  }) async {
    final dirs = <String>[];
    final home = _expandEnv(r'%USERPROFILE%');

    if (includeDownloads) {
      dirs.add(p.join(home, 'Downloads'));
    }
    if (includeDocuments) {
      dirs.add(p.join(home, 'Documents'));
    }
    if (includeDesktop) {
      dirs.add(p.join(home, 'Desktop'));
    }
    if (includeBooks) {
      dirs.add(p.join(home, 'Books'));
    }

    final allResults = <FileDiscoveryResult>[];
    for (final dirPath in dirs) {
      try {
        if (await io.Directory(dirPath).exists()) {
          final results = await scanDirectory(dirPath);
          allResults.addAll(results);
        }
      } catch (_) {}
    }
    return allResults;
  }

  // ============================================================
  // 工具方法
  // ============================================================

  static String _expandEnv(String path) {
    final env = Platform.environment;
    return path.replaceAllMapped(
      RegExp(r'%(\w+)%'),
      (m) => env[m.group(1)!] ?? m.group(0)!,
    );
  }

  static String _currentUser() {
    return Platform.environment['USERNAME'] ?? Platform.environment['USER'] ?? '';
  }

  @override
  Future<void> dispose() async {
    stopAllWatchers();
    await super.dispose();
  }
}