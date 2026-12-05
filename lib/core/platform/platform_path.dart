import 'dart:io' as io;

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart'
    show getApplicationDocumentsDirectory, getApplicationCacheDirectory;

final class PlatformPath {
  PlatformPath._();

  /// 应用支持的所有文件扩展名（小写，无点）
  static const Set<String> supportedExtensions = {
    'epub', 'pdf', 'mobi', 'azw3', 'azw', 'txt', 'fb2',
    'djvu', 'cbr', 'cbz', 'cb7', 'cbt',
    'docx', 'md', 'markdown', 'html', 'htm', 'xhtml',
    // 图片格式
    'jpg', 'jpeg', 'png', 'gif', 'bmp', 'webp',
    // 音频格式
    'mp3', 'wav', 'ogg', 'flac', 'aac', 'm4a',
  };

  static bool get isAndroid => io.Platform.isAndroid;
  static bool get isWindows => io.Platform.isWindows;
  static bool get isLinux => io.Platform.isLinux;
  static bool get isMacOS => io.Platform.isMacOS;
  static bool get isDesktop => isWindows || isLinux || isMacOS;

  static String normalize(String path) {
    if (path.isEmpty) return path;
    var result = path.replaceAll('\\', '/');
    while (result.contains('//')) {
      result = result.replaceAll('//', '/');
    }
    if (result.endsWith('/') && result.length > 1) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  static Future<String> toLocalPath(String pathOrUri, {bool strict = false}) async {
    if (pathOrUri.startsWith('content://')) {
      return _safToLocalCache(pathOrUri, strict: strict);
    }
    if (pathOrUri.startsWith('file://')) {
      return Uri.parse(pathOrUri).toFilePath();
    }
    return normalize(pathOrUri);
  }

  static Future<String> getAppDataDir() async {
    final dir = await getApplicationDocumentsDirectory();
    return dir.path;
  }

  static Future<String> getCoverCacheDir() async {
    final cacheDir = await getApplicationCacheDirectory();
    final coverDir = io.Directory(p.join(cacheDir.path, 'covers'));
    if (!await coverDir.exists()) {
      await coverDir.create(recursive: true);
    }
    return coverDir.path;
  }

  static bool isContentUri(String path) {
    return path.startsWith('content://');
  }

  static String fileName(String path) {
    if (path.isEmpty) return '';
    final normalized = path.replaceAll('\\', '/');
    final lastSlash = normalized.lastIndexOf('/');
    if (lastSlash >= 0 && lastSlash < normalized.length - 1) {
      return normalized.substring(lastSlash + 1);
    }
    return normalized;
  }

  /// 监视目录的易读名称；SAF URI 取授权树的最后一级目录。
  static String directoryName(String path) {
    if (!isContentUri(path)) return p.basename(normalize(path));
    try {
      final decoded = Uri.decodeComponent(path);
      final tree = RegExp(r'/tree/([^/?]+)').firstMatch(decoded)?.group(1);
      final documentId = tree ?? decoded;
      final name = p.basename(documentId.replaceAll(':', '/'));
      return name.isEmpty ? '授权目录' : name;
    } catch (_) {
      return '授权目录';
    }
  }

  static String extension(String path) {
    if (path.isEmpty) return '';
    final name = fileName(path);
    final lastDot = name.lastIndexOf('.');
    if (lastDot < 0 || lastDot >= name.length - 1) return '';
    return name.substring(lastDot + 1).toLowerCase();
  }

  static Future<bool> exists(String path) async {
    try {
      return await io.File(path).exists();
    } catch (_) {
      return false;
    }
  }

  static Future<io.FileStat?> stat(String path) async {
    try {
      return await io.File(path).stat();
    } catch (_) {
      return null;
    }
  }

  static String canonicalize(String path) {
    if (path.startsWith('content://') || path.startsWith('file://')) {
      return Uri.parse(path).toString();
    }
    return Uri.file(normalize(path)).toString();
  }

  static Future<String> _safToLocalCache(String safUri, {required bool strict}) async {
    try {
      const channel = MethodChannel('com.example.yunji/saf');
      // Kotlin 侧直接把文件流式复制到缓存目录，返回本地路径，
      // 避免通过 MethodChannel 传输大文件数据（Android Binder ~1MB 限制）
      final String? localPath = await channel.invokeMethod<String>('readFile', safUri);
      if (localPath != null && localPath.isNotEmpty) {
        return localPath;
      }
      if (strict) {
        throw PlatformException(code: 'CACHE_ERROR', message: '未能读取所选文件');
      }
    } catch (_) {
      if (strict) rethrow;
    }
    return safUri;
  }
}