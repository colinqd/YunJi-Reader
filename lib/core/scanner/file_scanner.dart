import 'dart:async';
import 'dart:io' as io;

import 'package:convert/convert.dart';
import 'package:flutter/foundation.dart' show protected;
import 'package:path/path.dart' as p;
import 'package:crypto/crypto.dart';
import 'package:logging/logging.dart';

import '../database/database.dart';
import '../platform/platform_path.dart';

final _logger = Logger('FileScanner');

/// 委托到 PlatformPath 单一来源
const supportedExtensions = PlatformPath.supportedExtensions;

final class FileDiscoveryResult {
  final String filePath;
  final String? fileUri;
  final int fileSize;
  final String extension;
  final DateTime modifiedAt;
  String? cachedHash;

  FileDiscoveryResult({
    required this.filePath,
    this.fileUri,
    required this.fileSize,
    required this.extension,
    required this.modifiedAt,
    this.cachedHash,
  });

  @override
  String toString() =>
      'FileDiscoveryResult(path: $filePath, ext: $extension, size: $fileSize)';
}

enum ScanMode { manual, scheduled, directoryWatch }

final class ScanProgress {
  final int totalFound;
  final int processed;
  final int imported;
  final int skipped;
  final int failed;
  final String? currentFile;

  const ScanProgress({
    required this.totalFound,
    required this.processed,
    required this.imported,
    required this.skipped,
    required this.failed,
    this.currentFile,
  });

  double get percentage => totalFound > 0 ? processed / totalFound : 0.0;
}

const _commonDirectoriesAndroid = [
  '/storage/emulated/0/Download',
  '/storage/emulated/0/Documents',
  '/storage/emulated/0/Books',
  '/storage/emulated/0/MyBooks',
  '/storage/emulated/0/eBooks',
  '/storage/emulated/0/DCIM/Books',
];

const _commonDirectoriesWindows = [
  r'%USERPROFILE%\Downloads',
  r'%USERPROFILE%\Documents',
  r'%USERPROFILE%\Desktop',
  r'%USERPROFILE%\Books',
];

abstract class FileScanner {
  Future<List<FileDiscoveryResult>> scanDirectory(
    String directoryPath, {
    int maxDepth,
    bool followSymlinks,
    List<String>? allowedExtensions,
  });

  Stream<FileDiscoveryResult> scanDirectoryStream(
    String directoryPath, {
    int maxDepth,
    bool followSymlinks,
    List<String>? allowedExtensions,
  });

  Future<List<FileDiscoveryResult>> scanCommonDirectories();

  Future<String?> computeFileHash(String filePath);

  Stream<ScanProgress> get scanProgressStream;

  Future<void> dispose();
}

class BaseFileScanner implements FileScanner {
  final AppDatabase _db;

  /// 子类（如 WindowsFileScanner）访问数据库的受保护入口
  @protected
  AppDatabase get db => _db;

  final StreamController<ScanProgress> _progressController =
      StreamController<ScanProgress>.broadcast();

  String? _scanRecordId;
  int _totalFound = 0;
  int _imported = 0;
  int _skipped = 0;
  int _failed = 0;
  int _processed = 0;

  BaseFileScanner(this._db);

  @override
  Stream<ScanProgress> get scanProgressStream => _progressController.stream;

  // ============================================================
  // 目录扫描
  // ============================================================

  @override
  Future<List<FileDiscoveryResult>> scanDirectory(
    String directoryPath, {
    int maxDepth = 5,
    bool followSymlinks = false,
    List<String>? allowedExtensions,
  }) async {
    final results = <FileDiscoveryResult>[];
    final extensions = allowedExtensions ?? supportedExtensions.toList();
    final dir = io.Directory(directoryPath);

    try {
      if (!await dir.exists()) {
        _logger.fine('Directory not found: $directoryPath');
        return results;
      }
    } catch (e) {
      _logger.warning('Error checking directory existence: $directoryPath', e);
      return results;
    }

    await _scanRecursive(dir, results, extensions, 0, maxDepth, followSymlinks);
    _logger.info('Scanned $directoryPath: found ${results.length} files');
    return results;
  }

  @override
  Stream<FileDiscoveryResult> scanDirectoryStream(
    String directoryPath, {
    int maxDepth = 5,
    bool followSymlinks = false,
    List<String>? allowedExtensions,
  }) async* {
    final extensions = allowedExtensions ?? supportedExtensions.toList();
    final dir = io.Directory(directoryPath);

    try {
      if (!await dir.exists()) return;
    } catch (_) {
      return;
    }

    final dirsToVisit = <_DirEntry>[ _DirEntry(dir, 0) ];

    while (dirsToVisit.isNotEmpty) {
      final entry = dirsToVisit.removeAt(0);

      if (entry.depth > maxDepth) continue;

      try {
        final entities = entry.dir.listSync();

        for (final entity in entities) {
          final isLink = await io.FileSystemEntity.isLink(entity.path);
          if (isLink && !followSymlinks) continue;

          if (entity is io.Directory) {
            if (!_isSystemDir(entity.path)) {
              dirsToVisit.add(_DirEntry(entity, entry.depth + 1));
            }
          } else if (entity is io.File) {
            final ext = p.extension(entity.path).replaceAll('.', '').toLowerCase();
            if (extensions.contains(ext)) {
              final stat = await entity.stat();
              final result = FileDiscoveryResult(
                filePath: entity.path,
                fileSize: stat.size,
                extension: ext,
                modifiedAt: stat.modified,
              );
              yield result;
            }
          }
        }
      } catch (e) {
        _logger.fine('Error scanning ${entry.dir.path}: $e');
      }
    }
  }

  Future<void> _scanRecursive(
    io.Directory dir,
    List<FileDiscoveryResult> results,
    List<String> extensions,
    int currentDepth,
    int maxDepth,
    bool followSymlinks,
  ) async {
    if (currentDepth > maxDepth) return;

    Stream<io.FileSystemEntity> entityStream;
    try {
      entityStream = dir.list(followLinks: followSymlinks);
    } catch (e) {
      _logger.fine('Error listing directory ${dir.path}: $e');
      return;
    }

    try {
      await for (final entity in entityStream) {
        try {
          if (!followSymlinks && await io.FileSystemEntity.isLink(entity.path)) {
            continue;
          }
        } catch (_) {
          continue;
        }

        if (entity is io.Directory) {
          if (!_isSystemDir(entity.path)) {
            await _scanRecursive(
              entity, results, extensions,
              currentDepth + 1, maxDepth, followSymlinks,
            );
          }
        } else if (entity is io.File) {
          final ext = p.extension(entity.path).replaceAll('.', '').toLowerCase();
          if (extensions.contains(ext)) {
            try {
              final stat = await entity.stat();
              results.add(FileDiscoveryResult(
                filePath: entity.path,
                fileSize: stat.size,
                extension: ext,
                modifiedAt: stat.modified,
              ));
            } catch (e) {
              _logger.fine('Error reading file stat ${entity.path}: $e');
            }
          }
        }
      }
    } catch (e) {
      _logger.fine('Error iterating directory ${dir.path}: $e');
    }
  }

  // ============================================================
  // 系统目录过滤
  // ============================================================

  bool _isSystemDir(String path) {
    final name = p.basename(path).toLowerCase();
    if (name.isEmpty) return false;
    if (name.startsWith('.')) return true;
    const systemDirs = {
      'android',
      'system volume information',
      r'$recycle.bin',
      'node_modules',
      '__macosx',
      'lost+found',
      'recycler',
      'windows',
      'program files',
      'program files (x86)',
      'programdata',
    };
    return systemDirs.contains(name);
  }

  // ============================================================
  // 常见目录扫描
  // ============================================================

  @override
  Future<List<FileDiscoveryResult>> scanCommonDirectories() async {
    final allResults = <FileDiscoveryResult>[];
    final commonDirs = PlatformPath.isWindows
        ? _commonDirectoriesWindows.map(_expandEnvVars).toList()
        : _commonDirectoriesAndroid;

    for (final dirPath in commonDirs) {
      try {
        final dir = io.Directory(dirPath);
        if (await dir.exists()) {
          _logger.info('Scanning common directory: $dirPath');
          final results = await scanDirectory(dirPath);
          allResults.addAll(results);
        }
      } catch (e) {
        _logger.fine('Skipping directory $dirPath: $e');
      }
    }

    return allResults;
  }

  String _expandEnvVars(String path) {
    final env = io.Platform.environment;
    return path.replaceAllMapped(
      RegExp(r'%(\w+)%'),
      (m) => env[m.group(1)!] ?? m.group(0)!,
    );
  }

  // ============================================================
  // 哈希计算
  // ============================================================

  @override
  Future<String?> computeFileHash(String filePath) async {
    try {
      final file = io.File(filePath);
      if (!await file.exists()) {
        _logger.warning('File not found for hash: $filePath');
        return null;
      }

      // 流式分块读取，避免大文件 OOM
      const chunkSize = 64 * 1024;
      final sink = AccumulatorSink<Digest>();
      final converter = sha256.startChunkedConversion(sink);
      final raf = await file.open();
      try {
        final buffer = List<int>.filled(chunkSize, 0);
        while (true) {
          final read = await raf.readInto(buffer);
          if (read <= 0) break;
          converter.add(buffer.sublist(0, read));
        }
      } finally {
        await raf.close();
        converter.close();
      }
      return sink.events.single.toString();
    } catch (e) {
      _logger.severe('Failed to compute hash for $filePath', e);
      return null;
    }
  }

  // ============================================================
  // 去重过滤
  // ============================================================

  Future<List<FileDiscoveryResult>> filterNewFiles(
    List<FileDiscoveryResult> candidates,
  ) async {
    final newFiles = <FileDiscoveryResult>[];

    for (final candidate in candidates) {
      final hash = await computeFileHash(candidate.filePath);
      if (hash == null) {
        _failed++;
        _processed++;
        continue;
      }

      candidate.cachedHash = hash;

      try {
        final existing = await _db.getBookByHash(hash);
        if (existing == null) {
          newFiles.add(candidate);
        } else {
          _skipped++;
        }
      } catch (e) {
        _logger.warning('DB lookup failed for hash $hash: $e');
        _failed++;
      }
      _processed++;
      _emitProgress(candidate.filePath);
    }

    return newFiles;
  }

  // ============================================================
  // 进度追踪
  // ============================================================

  void _emitProgress(String? currentFile) {
    _progressController.add(ScanProgress(
      totalFound: _totalFound,
      processed: _processed,
      imported: _imported,
      skipped: _skipped,
      failed: _failed,
      currentFile: currentFile,
    ));
  }

  void reset() {
    _totalFound = 0;
    _imported = 0;
    _skipped = 0;
    _failed = 0;
    _processed = 0;
  }

  void setTotalFound(int count) {
    _totalFound = count;
  }

  Future<void> startScanRecord(ScanMode mode, {String? scanPath}) async {
    final record = await _db.startScanRecord(mode.name, scanPath: scanPath);
    _scanRecordId = record.id;
    reset();
  }

  Future<void> completeScanRecord() async {
    if (_scanRecordId != null) {
      await _db.completeScanRecord(
        _scanRecordId!,
        _totalFound,
        _imported,
        _skipped,
        _failed,
      );
    }
  }

  void incrementImported() => _imported++;
  void incrementFailed() => _failed++;
  void incrementSkipped() => _skipped++;
  void incrementProcessed() => _processed++;
  String? get scanRecordId => _scanRecordId;

  @override
  Future<void> dispose() async {
    await _progressController.close();
  }
}

class _DirEntry {
  final io.Directory dir;
  final int depth;
  const _DirEntry(this.dir, this.depth);
}