import 'dart:io';
import 'dart:typed_data';

import 'package:charset_converter/charset_converter.dart';
import 'package:logging/logging.dart';

import '../../models/book.dart' show BookFormat;
import '../../models/reader_content.dart';

final _logger = Logger('TxtReader');

class TxtReader {
  /// 解析 TXT 文件
  static Future<ReaderBook> parse(String filePath, {required String bookId}) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        throw FileNotFoundException(filePath);
      }

      // 读取文件内容，尝试多种编码
      String content = await _readWithEncoding(file);

      // 按章节分割（识别常见章节标记）
      final chapters = _splitChapters(content);

      // 如果没有识别到章节标记，将整个文件作为一章
      if (chapters.isEmpty) {
        chapters.add(MapEntry('全文', content));
      }

      // 转换为 ReaderChapter
      final readerChapters = <ReaderChapter>[];
      final tocItems = <ReaderTocItem>[];
      int estimatedPage = 1;

      for (int i = 0; i < chapters.length; i++) {
        final entry = chapters[i];
        final paragraphs = _textToParagraphs(entry.value);

        final charCount = paragraphs.fold<int>(0, (sum, p) => sum + p.text.length);
        final chapterPages = (charCount / 800).ceil().clamp(1, 9999);

        final chapterId = 'ch_$i';
        readerChapters.add(ReaderChapter(
          id: chapterId,
          title: entry.key,
          paragraphs: paragraphs,
        ));

        tocItems.add(ReaderTocItem(
          id: chapterId,
          title: entry.key,
          pageNumber: estimatedPage,
          chapterIndex: i,
        ));

        estimatedPage += chapterPages;
      }

      return ReaderBook(
        bookId: bookId,
        title: _fileNameToTitle(filePath),
        author: 'Unknown',
        format: BookFormat.txt,
        chapters: readerChapters,
        toc: tocItems,
        totalPages: estimatedPage - 1,
        filePath: filePath,
      );
    } catch (e, st) {
      _logger.severe('TXT parsing failed: $filePath', e, st);
      return ReaderBook(
        bookId: bookId,
        title: _fileNameToTitle(filePath),
        author: 'Unknown',
        format: BookFormat.txt,
        chapters: [],
        toc: [],
        totalPages: 0,
        filePath: filePath,
      );
    }
  }

  /// 尝试多种编码读取文件
  static Future<String> _readWithEncoding(File file) async {
    final bytes = await file.readAsBytes();

    // 尝试 UTF-8
    try {
      final content = String.fromCharCodes(bytes);
      // 检查是否有乱码（大量替换字符）
      final replacementCount = '�'.allMatches(content).length;
      if (replacementCount < bytes.length ~/ 100) {
        return content;
      }
    } catch (_) {}

    // 尝试 GBK
    try {
      final content = await _decodeGbk(bytes);
      if (content != null) return content;
    } catch (_) {}

    // 尝试 Big5
    try {
      final content = await _decodeBig5(bytes);
      if (content != null) return content;
    } catch (_) {}

    // 回退到 UTF-8（可能有乱码）
    return String.fromCharCodes(bytes);
  }

  /// GBK 解码
  static Future<String?> _decodeGbk(List<int> bytes) async {
    try {
      return await CharsetConverter.decode('GBK', Uint8List.fromList(bytes));
    } catch (e) {
      _logger.warning('GBK decode failed', e);
      return null;
    }
  }

  /// Big5 解码
  static Future<String?> _decodeBig5(List<int> bytes) async {
    try {
      return await CharsetConverter.decode('Big5', Uint8List.fromList(bytes));
    } catch (e) {
      _logger.warning('Big5 decode failed', e);
      return null;
    }
  }

  /// 按章节标记分割文本
  static List<MapEntry<String, String>> _splitChapters(String content) {
    final chapters = <MapEntry<String, String>>[];

    // 常见中文章节标记
    final chapterPatterns = [
      RegExp(r'^第[一二三四五六七八九十百千万零\d]+[章节回卷集部篇]', multiLine: true),
      RegExp(r'^Chapter\s+\d+', caseSensitive: false, multiLine: true),
      RegExp(r'^卷[一二三四五六七八九十百千万零\d]+', multiLine: true),
    ];

    // 找到所有章节起始位置
    final matches = <RegExpMatch>[];
    for (final pattern in chapterPatterns) {
      matches.addAll(pattern.allMatches(content));
    }

    if (matches.isEmpty) return chapters;

    // 按位置排序
    matches.sort((a, b) => a.start.compareTo(b.start));

    for (int i = 0; i < matches.length; i++) {
      final match = matches[i];
      final title = match.group(0)?.trim() ?? 'Chapter ${i + 1}';
      final start = match.start;
      final end = i + 1 < matches.length ? matches[i + 1].start : content.length;
      final chapterContent = content.substring(start, end).trim();
      chapters.add(MapEntry(title, chapterContent));
    }

    // 如果第一章之前有内容，作为序章
    if (matches.isNotEmpty && matches.first.start > 0) {
      final prologue = content.substring(0, matches.first.start).trim();
      if (prologue.isNotEmpty) {
        chapters.insert(0, MapEntry('序', prologue));
      }
    }

    return chapters;
  }

  /// 文本转段落列表
  static List<ReaderParagraph> _textToParagraphs(String text) {
    final paragraphs = <ReaderParagraph>[];

    // 按空行或缩进分割段落
    final lines = text.split(RegExp(r'\n'));
    final buffer = StringBuffer();

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        if (buffer.isNotEmpty) {
          paragraphs.add(ReaderParagraph(text: buffer.toString().trim()));
          buffer.clear();
        }
      } else {
        if (buffer.isNotEmpty) buffer.write('\n');
        buffer.write(trimmed);
      }
    }
    if (buffer.isNotEmpty) {
      paragraphs.add(ReaderParagraph(text: buffer.toString().trim()));
    }

    return paragraphs;
  }

  static String _fileNameToTitle(String filePath) {
    final name = filePath.split(Platform.pathSeparator).last;
    return name.replaceAll(RegExp(r'\.\w+$'), '').trim();
  }
}

class FileNotFoundException implements Exception {
  final String path;
  FileNotFoundException(this.path);
  @override
  String toString() => 'File not found: $path';
}
