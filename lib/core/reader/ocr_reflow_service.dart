import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../models/book.dart' show BookFormat;
import '../../models/reader_content.dart';
import 'image_reader.dart' show ImageReader, ImageRgba;
import 'pdf_text_extractor.dart' show PdfTextExtractor, RgbaBitmap;

final _logger = Logger('OcrReflowService');

/// OCR 再排版的实时进度
class OcrProgress {
  /// 当前已处理完成的页数
  final int done;

  /// 待处理的总页数
  final int total;

  /// 0.0 - 1.0
  double get ratio => total == 0 ? 0.0 : done / total;

  const OcrProgress({required this.done, required this.total});
}

/// 单页 OCR 识别结果（内部使用）
class OcrPageResult {
  final int pageIndex;
  final String text;
  final double confidence;

  const OcrPageResult({
    required this.pageIndex,
    required this.text,
    required this.confidence,
  });
}

/// OCR 再排版服务
///
/// 核心职责：
/// 1. 把 PDF / 图片 渲染为 RGBA 位图
/// 2. 调用原生 OCR 引擎识别文字
/// 3. 把每页识别结果组装为可重排的 [ReaderBook]
/// 4. 缓存识别结果到本地文件，避免重复识别
///
/// 不直接依赖 OcrEngine FFI，而是接受一个 [OcrRecognizeFn] 函数，
/// 这样便于在测试中注入模拟实现。
typedef OcrRecognizeFn = ({String text, double confidence}) Function(
    Uint8List pixels, int width, int height);

class OcrReflowService {
  final OcrRecognizeFn _recognize;
  final Future<Directory> Function() _cacheDirProvider;

  OcrReflowService({
    required OcrRecognizeFn recognize,
    Future<Directory> Function()? cacheDirProvider,
  })  : _recognize = recognize,
        _cacheDirProvider =
            cacheDirProvider ?? _defaultCacheDirProvider;

  static Future<Directory> _defaultCacheDirProvider() async {
    final dir = await getTemporaryDirectory();
    final cacheDir = Directory(p.join(dir.path, 'ocr_reflow'));
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    return cacheDir;
  }

  /// 将文件转为可重排的 [ReaderBook]
  /// [bookId]: 数据库中的书籍 ID
  /// [format]: 文件格式（仅支持 pdf / image）
  /// [languages]: OCR 识别语种（默认 chi_sim+eng）
  Stream<OcrProgress> reflow({
    required String filePath,
    required String bookId,
    required BookFormat format,
    void Function(ReaderBook)? onComplete,
  }) async* {
    if (format != BookFormat.pdf && format != BookFormat.image) {
      throw ArgumentError(
          'OcrReflowService only supports PDF or image, got $format');
    }

    // 1. 尝试从缓存加载
    final cached = await _loadFromCache(filePath);
    if (cached != null) {
      onComplete?.call(cached);
      yield const OcrProgress(done: 1, total: 1);
      return;
    }

    // 2. 计算总页数
    int totalPages;
    if (format == BookFormat.pdf) {
      totalPages = await PdfTextExtractor.getPageCount(filePath) ?? 0;
    } else {
      totalPages = 1;
    }

    if (totalPages == 0) {
      yield const OcrProgress(done: 0, total: 0);
      return;
    }

    // 3. 逐页识别
    final pageResults = <OcrPageResult>[];
    int done = 0;
    yield OcrProgress(done: 0, total: totalPages);

    for (int page = 1; page <= totalPages; page++) {
      try {
        RgbaBitmap? rgba;
        if (format == BookFormat.pdf) {
          rgba = await PdfTextExtractor.renderPageRgba(
            filePath,
            page,
            width: 1080,
          );
        }
        ImageRgba? imageRgba;
        if (format == BookFormat.image) {
          imageRgba = await ImageReader.readRgba(filePath);
        }

        final (pixels, width, height) = _normalizeBitmap(rgba, imageRgba);
        if (pixels == null || width == 0 || height == 0) {
          pageResults.add(OcrPageResult(
              pageIndex: page, text: '', confidence: 0.0));
        } else {
          final result = _recognize(pixels, width, height);
          pageResults.add(OcrPageResult(
            pageIndex: page,
            text: result.text,
            confidence: result.confidence,
          ));
        }
      } catch (e, st) {
        _logger.warning('OCR page $page failed: $e\n$st');
        pageResults.add(OcrPageResult(
            pageIndex: page, text: '', confidence: 0.0));
      }
      done++;
      yield OcrProgress(done: done, total: totalPages);
    }

    // 4. 组装 ReaderBook
    final readerBook = _buildReaderBook(
      bookId: bookId,
      filePath: filePath,
      format: format,
      pageResults: pageResults,
    );

    // 5. 写入缓存
    await _saveToCache(filePath, readerBook);
    onComplete?.call(readerBook);
  }

  /// 同步一次性获取（不暴露进度）：用于测试和简单调用
  Future<ReaderBook?> reflowOnce({
    required String filePath,
    required String bookId,
    required BookFormat format,
  }) async {
    ReaderBook? result;
    await for (final _ in reflow(
      filePath: filePath,
      bookId: bookId,
      format: format,
      onComplete: (book) => result = book,
    )) {}
    return result;
  }

  // --- 内部辅助 ---

  (Uint8List? pixels, int width, int height) _normalizeBitmap(
    RgbaBitmap? pdfRgba,
    ImageRgba? imgRgba,
  ) {
    if (pdfRgba != null) {
      return (pdfRgba.pixels, pdfRgba.width, pdfRgba.height);
    }
    if (imgRgba != null) {
      return (imgRgba.pixels, imgRgba.width, imgRgba.height);
    }
    return (null, 0, 0);
  }

  ReaderBook _buildReaderBook({
    required String bookId,
    required String filePath,
    required BookFormat format,
    required List<OcrPageResult> pageResults,
  }) {
    final chapters = <ReaderChapter>[];
    final toc = <ReaderTocItem>[];
    final fileName = p.basenameWithoutExtension(filePath);

    for (final pr in pageResults) {
      final paragraphs = _splitIntoParagraphs(pr.text);
      final chapterTitle = format == BookFormat.image
          ? fileName
          : '第 ${pr.pageIndex} 页';
      chapters.add(ReaderChapter(
        id: format == BookFormat.image
            ? 'image_page'
            : 'ocr_page_${pr.pageIndex}',
        title: chapterTitle,
        paragraphs: paragraphs,
        originalPageNumber: pr.pageIndex,
      ));
      toc.add(ReaderTocItem(
        id: format == BookFormat.image
            ? 'image_page'
            : 'ocr_page_${pr.pageIndex}',
        title: chapterTitle,
        pageNumber: pr.pageIndex,
        chapterIndex: pr.pageIndex - 1,
      ));
    }

    return ReaderBook(
      bookId: bookId,
      title: fileName,
      author: 'Unknown',
      format: format,
      chapters: chapters,
      toc: toc,
      totalPages: pageResults.isEmpty ? 1 : pageResults.length,
      mode: ReaderMode.ocrReflow,
      filePath: filePath,
    );
  }

  /// 把识别文本按空行拆分为段落；保留顺序与原始换行
  List<ReaderParagraph> _splitIntoParagraphs(String text) {
    if (text.trim().isEmpty) return const [];
    // 按双换行 / 单换行分别尝试
    final blocks = text.split(RegExp(r'\n\s*\n'));
    final paragraphs = <ReaderParagraph>[];
    for (final block in blocks) {
      final lines = block
          .split('\n')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (lines.isEmpty) continue;
      final joined = lines.join(' ');
      // 长度 <= 30 视为标题，过短视为正文。
      // 标题/正文判断先按长度初判；后续若需要更精细的判断，
      // 可以接入字体大小、上下文等信号。
      final style = joined.length <= 30
          ? ParagraphStyle.heading2
          : ParagraphStyle.body;
      paragraphs.add(ReaderParagraph(text: joined, style: style));
    }
    return paragraphs;
  }

  // -- 公共包装（仅供测试使用） --

  /// 仅供测试使用：[_splitIntoParagraphs] 的公共包装
  @visibleForTesting
  List<ReaderParagraph> splitIntoParagraphsPublic(String text) =>
      _splitIntoParagraphs(text);

  /// 仅供测试使用：[_encode] 的公共包装
  @visibleForTesting
  String encodePublic(ReaderBook book) => _encode(book);

  /// 仅供测试使用：[_decode] 的公共包装
  @visibleForTesting
  ReaderBook? decodePublic(String json) => _decode(json);

  /// 仅供测试使用：[_loadFromCache] 的公共包装
  @visibleForTesting
  Future<ReaderBook?> loadFromCachePublic(String filePath) =>
      _loadFromCache(filePath);

  /// 仅供测试使用：[_saveToCache] 的公共包装
  @visibleForTesting
  Future<void> saveToCachePublic(String filePath, ReaderBook book) =>
      _saveToCache(filePath, book);

  // --- 缓存：使用应用缓存目录，文件名基于文件 hash ---

  Future<String> _cachePath(String filePath) async {
    final hash = _hashFilePath(filePath);
    final dir = await _cacheDirProvider();
    return p.join(dir.path, '$hash.json');
  }

  String _hashFilePath(String filePath) {
    final digest = sha256.convert(filePath.codeUnits);
    return digest.toString();
  }

  Future<ReaderBook?> _loadFromCache(String filePath) async {
    try {
      final path = await _cachePath(filePath);
      final file = File(path);
      if (!await file.exists()) return null;
      final json = await file.readAsString();
      return _decode(json);
    } catch (e) {
      _logger.warning('Load OCR cache failed: $e');
      return null;
    }
  }

  Future<void> _saveToCache(String filePath, ReaderBook book) async {
    try {
      final path = await _cachePath(filePath);
      final file = File(path);
      await file.writeAsString(_encode(book), flush: true);
    } catch (e) {
      _logger.warning('Save OCR cache failed: $e');
    }
  }

  /// 编码：使用与 ReaderBook 字段一一对应的 JSON
  String _encode(ReaderBook book) {
    final chapters = book.chapters.map((c) => {
          'id': c.id,
          'title': c.title,
          'paragraphs': c.paragraphs
              .map((p) => {'text': p.text, 'style': p.style.name})
              .toList(),
          'originalPageNumber': c.originalPageNumber,
        }).toList();
    final toc = book.toc
        .map((t) => {
              'id': t.id,
              'title': t.title,
              'pageNumber': t.pageNumber,
              'chapterIndex': t.chapterIndex,
            })
        .toList();
    final data = {
      'bookId': book.bookId,
      'title': book.title,
      'author': book.author,
      'format': book.format.name,
      'chapters': chapters,
      'toc': toc,
      'totalPages': book.totalPages,
      'mode': book.mode.name,
      'filePath': book.filePath,
    };
    return jsonEncode(data);
  }

  ReaderBook? _decode(String jsonStr) {
    try {
      final data = jsonDecode(jsonStr);
      if (data is! Map<String, dynamic>) return null;
      final chapters = (data['chapters'] as List<dynamic>? ?? [])
          .map((c) => ReaderChapter(
                id: c['id'] as String,
                title: c['title'] as String,
                paragraphs: (c['paragraphs'] as List<dynamic>? ?? [])
                    .map((p) => ReaderParagraph(
                          text: p['text'] as String,
                          style: _parseParagraphStyle(p['style'] as String?),
                        ))
                    .toList(),
                originalPageNumber: c['originalPageNumber'] as int?,
              ))
          .toList();
      final toc = (data['toc'] as List<dynamic>? ?? [])
          .map((t) => ReaderTocItem(
                id: t['id'] as String,
                title: t['title'] as String,
                pageNumber: t['pageNumber'] as int,
                chapterIndex: t['chapterIndex'] as int,
              ))
          .toList();
      return ReaderBook(
        bookId: data['bookId'] as String,
        title: data['title'] as String,
        author: data['author'] as String? ?? 'Unknown',
        format: _parseBookFormat(data['format'] as String?),
        chapters: chapters,
        toc: toc,
        totalPages: data['totalPages'] as int? ?? 1,
        mode: _parseMode(data['mode'] as String?),
        filePath: data['filePath'] as String?,
      );
    } catch (e) {
      _logger.warning('Decode OCR cache failed: $e');
      return null;
    }
  }

  ParagraphStyle _parseParagraphStyle(String? name) {
    return ParagraphStyle.values.firstWhere(
      (e) => e.name == name,
      orElse: () => ParagraphStyle.body,
    );
  }

  BookFormat _parseBookFormat(String? name) {
    return BookFormat.values.firstWhere(
      (e) => e.name == name,
      orElse: () => BookFormat.unknown,
    );
  }

  ReaderMode _parseMode(String? name) {
    return ReaderMode.values.firstWhere(
      (e) => e.name == name,
      orElse: () => ReaderMode.ocrReflow,
    );
  }
}
