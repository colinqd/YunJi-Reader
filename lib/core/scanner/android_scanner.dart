import 'dart:async';
import 'dart:io' as io;

import 'package:path/path.dart' as p;
import 'package:logging/logging.dart';

import 'file_scanner.dart';
import '../platform/platform_path.dart';

final _logger = Logger('AndroidScanner');

final class AndroidFileScanner extends BaseFileScanner {
  AndroidFileScanner(super.db);

  // ============================================================
  // 存储设备发现（Android）
  // ============================================================

  Future<List<String>> discoverRemovableStorage() async {
    final storages = <String>[];

    try {
      final storageDir = io.Directory('/storage');
      if (await storageDir.exists()) {
        final entities = storageDir.listSync();
        for (final entity in entities) {
          if (entity is io.Directory) {
            final name = p.basename(entity.path);
            if (name.startsWith('.') || name == 'self') continue;
            if (entity.path == '/storage/emulated') {
              // 检查内部存储的子目录
              try {
                final emulatedDir = io.Directory('/storage/emulated');
                if (await emulatedDir.exists()) {
                  final emEntities = emulatedDir.listSync();
                  for (final em in emEntities) {
                    if (em is io.Directory && !p.basename(em.path).startsWith('.')) {
                      storages.add(em.path);
                    }
                  }
                }
              } catch (_) {}
              continue;
            }
            storages.add(entity.path);
          }
        }
      }
    } catch (e) {
      _logger.warning('Error discovering storage: $e');
    }

    return storages;
  }

  // ============================================================
  // Android 常见目录扫描
  // ============================================================

  @override
  Future<List<FileDiscoveryResult>> scanCommonDirectories() async {
    final allResults = <FileDiscoveryResult>[];

    const commonDirs = <String>[
      '/storage/emulated/0/Download',
      '/storage/emulated/0/Documents',
      '/storage/emulated/0/Books',
      '/storage/emulated/0/MyBooks',
      '/storage/emulated/0/eBooks',
      '/storage/emulated/0/DCIM/Books',
    ];

    for (final dirPath in commonDirs) {
      try {
        if (await io.Directory(dirPath).exists()) {
          _logger.info('Scanning Android common dir: $dirPath');
          final results = await scanDirectory(dirPath);
          allResults.addAll(results);
        }
      } catch (e) {
        _logger.fine('Skip Android dir $dirPath: $e');
      }
    }

    // SD卡扫描
    final storages = await discoverRemovableStorage();
    for (final storage in storages) {
      const sdDirs = ['Download', 'Documents', 'Books', 'eBooks'];
      for (final sub in sdDirs) {
        final sdPath = p.join(storage, sub);
        try {
          if (await io.Directory(sdPath).exists()) {
            _logger.info('Scanning SD card dir: $sdPath');
            final results = await scanDirectory(sdPath);
            allResults.addAll(results);
          }
        } catch (_) {}
      }
    }

    return allResults;
  }

  // ============================================================
  // SAF URI 处理（Android content://）
  // ============================================================

  Future<List<FileDiscoveryResult>> scanWithSafUri(
    String safUri, {
    int maxDepth = 5,
  }) async {
    final results = <FileDiscoveryResult>[];

    try {
      final localPath = await _resolveSafToLocal(safUri);
      if (localPath != null && await io.Directory(localPath).exists()) {
        return scanDirectory(localPath, maxDepth: maxDepth);
      }

      _logger.warning('Cannot resolve SAF URI locally: $safUri');
      // 不应通过原生 MethodChannel 调用 DocumentFile API 遍历文件树
      // flutter层通过 MethodChannel 调用原生 kotlin/swift 完成
    } catch (e) {
      _logger.severe('Error scanning SAF URI: $safUri', e);
    }

    return results;
  }

  Future<String?> _resolveSafToLocal(String safUri) async {
    if (!safUri.startsWith('content://')) {
      return safUri;
    }

    // 尝试通过路径映射解析常见 content:// URI
    // content://com.android.externalstorage.documents/tree/primary%3A...
    try {
      if (safUri.contains('primary')) {
        final decoded = Uri.decodeComponent(safUri);
        // 解出文档路径部分
        final docMatch = RegExp(r"primary(?:%3A|:)(.*)").firstMatch(decoded);
        if (docMatch != null) {
          var docPath = docMatch.group(1) ?? '';
          if (docPath.startsWith('Download') || docPath.startsWith('Documents')) {
            docPath = docPath.replaceFirst('/', '');
            final resolved = '/storage/emulated/0/$docPath';
            if (await io.Directory(resolved).exists()) {
              return resolved;
            }
          }
        }
      }
    } catch (_) {}

    // 不可解析，返回 null —— 调用方应使用 SAF DocumentFile API
    return null;
  }

  // ============================================================
  // 权限请求辅助
  // ============================================================

  Future<PermissionStatus> checkStoragePermission() async {
    try {
      // Android 11+ (API 30+): MANAGE_EXTERNAL_STORAGE
      // Android 10 (API 29): requestLegacyExternalStorage 在 Manifest 中声明
      // Android 9-: READ_EXTERNAL_STORAGE
      final dir = io.Directory('/storage/emulated/0');
      if (await dir.exists()) {
        try {
          await dir.list().first;
          return PermissionStatus.granted;
        } catch (_) {
          return PermissionStatus.denied;
        }
      }
      return PermissionStatus.unavailable;
    } catch (_) {
      return PermissionStatus.denied;
    }
  }

  // ============================================================
  // 跳过 Android 特殊系统目录
  // ============================================================

  static bool isAndroidSystemDir(String path) {
    final name = p.basename(path).toLowerCase();
    if (name.isEmpty) return false;
    if (name.startsWith('.')) return true;

    const androidSystemDirs = {
      'android',
      'data',
      'obb',
      'lost.dir',
      'media',
    };

    // 跳过 Android/data 和 Android/obb
    final normalized = PlatformPath.normalize(path);
    if (normalized.contains('/android/data') ||
        normalized.contains('/android/obb')) {
      return true;
    }

    return androidSystemDirs.contains(name);
  }

  @override
  Future<void> dispose() async {
    await super.dispose();
  }
}

enum PermissionStatus { granted, denied, restricted, permanentlyDenied, unavailable }