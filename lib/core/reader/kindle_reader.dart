import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:kindle_unpack/kindle_unpack.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../models/book.dart' show BookFormat;
import '../../models/reader_content.dart';
import 'book_file_meta.dart';
import 'epub_reader.dart';
import 'reader_exception.dart';

/// Kindle（MOBI/AZW/AZW3/KF8）阅读引擎。
///
/// 使用纯 Dart 的 kindle_unpack 把文件转成 EPUB3，写入缓存后复用现有 EPUB 引擎。
/// 注意：不支持 DRM 加密文件。
class KindleReader {
  static const int _maxFileSize = 300 << 20; // 300MB

  /// 解析为统一阅读内容模型。
  static Future<ReaderBook> parse(
    String filePath, {
    required String bookId,
    required BookFormat format,
    String? cacheDir,
  }) async {
    final source = File(filePath);
    final stat = await source.stat();
    if (stat.size > _maxFileSize) {
      throw const ReaderFormatException('Kindle 文件过大，暂不支持打开');
    }

    final dir = cacheDir ?? await _defaultCacheDir();
    final epubFile = File(p.join(dir, '$bookId.epub'));
    final stampFile = File(p.join(dir, '$bookId.stamp'));
    final stamp = '${stat.size}:${stat.modified.millisecondsSinceEpoch}';

    var cacheValid = false;
    if (await epubFile.exists() && await stampFile.exists()) {
      cacheValid = (await stampFile.readAsString()).trim() == stamp;
    }

    final bytes = await source.readAsBytes();
    final ({Map<String, Object?> meta, Uint8List? epub}) conversion;
    try {
      // 解析与转换都放到 isolate，避免大文件阻塞 UI。
      conversion = await Isolate.run(() {
        final kindle = KindleBook.fromBytes(bytes);
        final meta = <String, Object?>{
          'title': kindle.title,
          'authors': (kindle.exth?.authors ?? const <String>[]).toList(),
          'publisher': kindle.exth?.publisher,
          'description': kindle.exth?.description,
          'isbn': kindle.exth?.isbn,
          'language': kindle.exth?.language,
          'cover': kindle.images.cover?.data,
        };
        return (
          meta: meta,
          epub: cacheValid ? null : kindle.toEpub(),
        );
      });
    } catch (e) {
      throw _mapKindleError(e);
    }

    if (conversion.epub != null) {
      await File(dir).create(recursive: true);
      final tmp = File('${epubFile.path}.tmp');
      await tmp.writeAsBytes(conversion.epub!, flush: true);
      if (await epubFile.exists()) {
        await epubFile.delete();
      }
      await tmp.rename(epubFile.path);
      await stampFile.writeAsString(stamp, flush: true);
    }

    final base = await EpubReader.parse(epubFile.path, bookId: bookId);
    final meta = _metaFromMap(conversion.meta);
    return ReaderBook(
      bookId: bookId,
      title: meta.title ?? base.title,
      author: meta.author ?? base.author,
      format: format,
      chapters: base.chapters,
      toc: base.toc,
      totalPages: base.totalPages,
      mode: ReaderMode.reflow,
      filePath: filePath,
    );
  }

  /// 只读取元数据与封面，供导入阶段使用。
  static Future<BookFileMeta> inspect(String filePath) async {
    try {
      final stat = await File(filePath).stat();
      if (stat.size > _maxFileSize) return const BookFileMeta();
      final bytes = await File(filePath).readAsBytes();
      final meta = await Isolate.run(() {
        final kindle = KindleBook.fromBytes(bytes);
        return <String, Object?>{
          'title': kindle.title,
          'authors': (kindle.exth?.authors ?? const <String>[]).toList(),
          'publisher': kindle.exth?.publisher,
          'description': kindle.exth?.description,
          'isbn': kindle.exth?.isbn,
          'language': kindle.exth?.language,
          'cover': kindle.images.cover?.data,
        };
      });
      return _metaFromMap(meta);
    } catch (_) {
      return const BookFileMeta();
    }
  }

  /// 清理转换缓存。
  static Future<void> clearCache(String bookId, {String? cacheDir}) async {
    final dir = cacheDir ?? await _defaultCacheDir();
    final epub = File(p.join(dir, '$bookId.epub'));
    final stamp = File(p.join(dir, '$bookId.stamp'));
    if (await epub.exists()) await epub.delete();
    if (await stamp.exists()) await stamp.delete();
  }

  static BookFileMeta _metaFromMap(Map<String, Object?> map) {
    final authors = (map['authors'] as List?)?.cast<String>() ?? const <String>[];
    return BookFileMeta(
      title: map['title'] as String?,
      author: authors.isEmpty ? null : authors.join(', '),
      description: map['description'] as String?,
      publisher: map['publisher'] as String?,
      isbn: map['isbn'] as String?,
      language: map['language'] as String?,
      coverBytes: map['cover'] as Uint8List?,
    );
  }

  static ReaderFormatException _mapKindleError(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('drm') ||
        message.contains('encrypt') ||
        message.contains('serial') ||
        message.contains('pid')) {
      return const ReaderFormatException('此 Kindle 文件受 DRM 保护，暂不支持阅读');
    }
    return const ReaderFormatException('无法解析此 Kindle 文件（文件可能损坏）');
  }

  static Future<String> _defaultCacheDir() async {
    final base = await getApplicationCacheDirectory();
    final dir = Directory(p.join(base.path, 'kindle_epub'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }
}
