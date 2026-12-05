import 'dart:async';
import 'dart:io';

import 'package:koni_archive/io.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../models/book.dart' show BookFormat;
import '../../models/reader_content.dart';
import 'book_file_meta.dart';
import 'reader_exception.dart';

/// 漫画压缩包（CBR/CBZ/CB7/CBT）阅读引擎。
///
/// 用纯 Dart 的 koni_archive 解压出图片，按自然顺序排列后落到应用缓存目录，
/// 供阅读页按页显示。
class ComicReader {
  static const Set<String> imageExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.gif',
    '.webp',
    '.bmp',
  };

  static const int _maxPages = 10000;
  static const int _maxSingleFile = 80 << 20; // 80MB
  static const int _maxTotalSize = 2 << 30; // 2GB

  /// 解析为按页图片序列的阅读内容。
  static Future<ReaderBook> parse(
    String filePath, {
    required String bookId,
    String? title,
    String? author,
    String? cacheDir,
  }) async {
    final pages = await ensureExtracted(
      filePath,
      bookId: bookId,
      cacheDir: cacheDir,
    );
    return ReaderBook(
      bookId: bookId,
      title: title ?? _fileNameToTitle(filePath),
      author: author ?? 'Unknown Author',
      format: BookFormat.comic,
      chapters: const [],
      toc: const [],
      totalPages: pages.length,
      mode: ReaderMode.original,
      filePath: filePath,
      pageImagePaths: pages,
    );
  }

  /// 只读取页数与首图字节，供导入阶段生成封面，不解压整包。
  static Future<BookFileMeta> inspect(String archivePath) async {
    Archive? archive;
    try {
      archive = await openArchiveFile(archivePath);
      final entries = _selectEntries(archive.entries);
      if (entries.isEmpty) return const BookFileMeta();
      final coverBytes =
          await archive.readBytes(entries.first, maxSize: 32 << 20);
      return BookFileMeta(pageCount: entries.length, coverBytes: coverBytes);
    } catch (_) {
      return const BookFileMeta();
    } finally {
      await archive?.close();
    }
  }

  /// 确保压缩包内图片已解压到缓存，返回按阅读顺序排列的本地路径。
  static Future<List<String>> ensureExtracted(
    String archivePath, {
    required String bookId,
    String? cacheDir,
  }) async {
    final root = cacheDir ?? await _defaultCacheDir();
    final dir = Directory(p.join(root, bookId));
    final stat = await File(archivePath).stat();
    final stamp = '${stat.size}:${stat.modified.millisecondsSinceEpoch}';
    final manifestFile = File(p.join(dir.path, '.manifest'));

    if (await manifestFile.exists()) {
      final content = (await manifestFile.readAsString()).trim();
      final existing = await _listPageFiles(dir);
      if (content.startsWith(stamp) && existing.isNotEmpty) {
        return existing;
      }
    }

    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
    await dir.create(recursive: true);

    Archive? archive;
    try {
      archive = await openArchiveFile(archivePath);
      final entries = _selectEntries(archive.entries);
      if (entries.isEmpty) {
        throw const ReaderFormatException(
          '压缩包内未找到可阅读的图片（支持 jpg/png/gif/webp/bmp）',
        );
      }
      if (entries.length > _maxPages) {
        throw const ReaderFormatException('漫画页数过多，无法打开');
      }

      final paths = <String>[];
      var totalBytes = 0;
      for (var i = 0; i < entries.length; i++) {
        final entry = entries[i];
        if (entry.uncompressedSize > _maxSingleFile) {
          throw const ReaderFormatException('漫画中存在过大的图片，无法打开');
        }
        totalBytes += entry.uncompressedSize;
        if (totalBytes > _maxTotalSize) {
          throw const ReaderFormatException('漫画文件过大，无法打开');
        }

        final ext = _entryExtension(entry.path);
        final target = File(
          p.join(dir.path, '${(i + 1).toString().padLeft(5, '0')}$ext'),
        );
        final sink = target.openWrite();
        try {
          await for (final chunk in archive.openRead(entry)) {
            sink.add(chunk);
          }
          await sink.flush();
        } finally {
          await sink.close();
        }
        paths.add(target.path);
      }

      await manifestFile.writeAsString('$stamp:${paths.length}', flush: true);
      return paths;
    } on ReaderFormatException {
      rethrow;
    } catch (e) {
      throw _mapError(e);
    } finally {
      await archive?.close();
    }
  }

  /// 清理某本书的解压缓存。
  static Future<void> clearCache(String bookId, {String? cacheDir}) async {
    final root = cacheDir ?? await _defaultCacheDir();
    final dir = Directory(p.join(root, bookId));
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  /// 稳定自然排序：page2 排在 page10 之前。
  static int naturalCompare(String a, String b) {
    final pattern = RegExp(r'\d+|\D+');
    final left = pattern.allMatches(a.toLowerCase()).map((m) => m.group(0)!).toList();
    final right = pattern.allMatches(b.toLowerCase()).map((m) => m.group(0)!).toList();
    final length = left.length < right.length ? left.length : right.length;
    for (var i = 0; i < length; i++) {
      final x = left[i];
      final y = right[i];
      final nx = int.tryParse(x);
      final ny = int.tryParse(y);
      if (nx != null && ny != null) {
        final result = nx.compareTo(ny);
        if (result != 0) return result;
      } else {
        final result = x.compareTo(y);
        if (result != 0) return result;
      }
    }
    return left.length.compareTo(right.length);
  }

  // ---------------------------------------------------------------------------
  // 内部工具
  // ---------------------------------------------------------------------------

  static List<ArchiveEntry> _selectEntries(List<ArchiveEntry> entries) {
    final selected = entries.where(_isImageEntry).toList(growable: false);
    return selected..sort((a, b) => naturalCompare(a.path, b.path));
  }

  static bool _isImageEntry(ArchiveEntry entry) {
    if (entry.type != ArchiveEntryType.file) return false;
    final path = entry.path.replaceAll('\\', '/');
    if (path.startsWith('__MACOSX/') || path.contains('/__MACOSX/')) {
      return false;
    }
    final base = path.split('/').last;
    if (base.isEmpty || base.startsWith('.')) return false;
    final lower = base.toLowerCase();
    if (lower == 'thumbs.db' || lower == 'comicinfo.xml') return false;
    return imageExtensions.contains(_extensionOf(lower));
  }

  static String _entryExtension(String path) {
    final ext = _extensionOf(path.toLowerCase());
    return ext.isEmpty ? '.jpg' : ext;
  }

  static String _extensionOf(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0) return '';
    return path.substring(dot);
  }

  static Future<List<String>> _listPageFiles(Directory dir) async {
    if (!await dir.exists()) return const [];
    final files = await dir.list().where((e) => e is File).cast<File>().toList();
    final paths = files
        .map((f) => f.path)
        .where((path) => !path.endsWith('.manifest'))
        .toList()
      ..sort();
    return paths;
  }

  static ReaderFormatException _mapError(Object error) {
    if (error is EncryptedArchiveException || error is InvalidPasswordException) {
      return const ReaderFormatException('该漫画压缩包已加密，暂不支持打开');
    }
    if (error is SizeLimitExceededException) {
      return const ReaderFormatException('漫画文件过大，无法打开');
    }
    if (error is CorruptArchiveException ||
        error is UnsupportedFormatException ||
        error is ArchiveException) {
      return const ReaderFormatException('无法打开漫画压缩包（文件损坏或格式不支持）');
    }
    return const ReaderFormatException('无法打开漫画压缩包');
  }

  static Future<String> _defaultCacheDir() async {
    final base = await getApplicationCacheDirectory();
    final dir = Directory(p.join(base.path, 'comics'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  static String _fileNameToTitle(String filePath) {
    final name = filePath.split(Platform.pathSeparator).last;
    return name.replaceAll(RegExp(r'\.\w+$'), '').trim();
  }
}
