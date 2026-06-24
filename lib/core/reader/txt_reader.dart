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

    // 1. 检查 BOM
    if (bytes.length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) {
      return String.fromCharCodes(bytes.sublist(3));
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return String.fromCharCodes(bytes.sublist(2));
    }
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return _decodeUtf16Be(bytes.sublist(2));
    }

    // 2. 统计非 ASCII 字节比例（ASCII < 128）
    int nonAscii = 0;
    int highBytes = 0; // 0x80-0xFF
    final sample = bytes.length > 65536 ? bytes.sublist(0, 65536) : bytes;
    for (final b in sample) {
      if (b >= 0x80) {
        nonAscii++;
        highBytes++;
      }
    }
    final highRatio = sample.isEmpty ? 0.0 : highBytes / sample.length;

    // 3. 尝试 UTF-8 严格解码（必须是合法 UTF-8 序列）
    if (_isValidUtf8(bytes)) {
      final content = String.fromCharCodes(bytes);
      // 如果大部分内容是 ASCII（高字节比例 < 5%），直接接受 UTF-8
      if (highRatio < 0.05) return content;
      // 否则可能是 UTF-8 中文（合法 UTF-8 序列）也接受
      return content;
    }

    // 4. UTF-8 失败，尝试 GBK（最高优先级，因为中文最常见）
    try {
      final content = await _decodeGbk(bytes);
      if (content != null && content.isNotEmpty) {
        // GBK 文本几乎都是高字节
        if (highRatio > 0.2) return content;
      }
    } catch (_) {}

    // 5. 尝试 GB18030（GBK 超集）
    try {
      final content = await CharsetConverter.decode('GB18030', Uint8List.fromList(bytes));
      if (content != null && content.isNotEmpty && highRatio > 0.2) return content;
    } catch (_) {}

    // 6. 尝试 Big5（繁体中文）
    try {
      final content = await _decodeBig5(bytes);
      if (content != null && content.isNotEmpty && highRatio > 0.2) return content;
    } catch (_) {}

    // 7. 尝试 UTF-16 LE
    if (bytes.length % 2 == 0) {
      try {
        final result = _decodeUtf16Le(bytes);
        if (result.isNotEmpty) return result;
      } catch (_) {}
    }

    // 8. 回退：返回 UTF-8 字符串（可能乱码）
    return String.fromCharCodes(bytes);
  }

  /// 严格检查是否为合法 UTF-8
  static bool _isValidUtf8(List<int> bytes) {
    int i = 0;
    while (i < bytes.length) {
      final b = bytes[i];
      if (b < 0x80) {
        i++;
      } else if ((b & 0xE0) == 0xC0) {
        if (i + 1 >= bytes.length) return false;
        if ((bytes[i + 1] & 0xC0) != 0x80) return false;
        i += 2;
      } else if ((b & 0xF0) == 0xE0) {
        if (i + 2 >= bytes.length) return false;
        if ((bytes[i + 1] & 0xC0) != 0x80) return false;
        if ((bytes[i + 2] & 0xC0) != 0x80) return false;
        i += 3;
      } else if ((b & 0xF8) == 0xF0) {
        if (i + 3 >= bytes.length) return false;
        if ((bytes[i + 1] & 0xC0) != 0x80) return false;
        if ((bytes[i + 2] & 0xC0) != 0x80) return false;
        if ((bytes[i + 3] & 0xC0) != 0x80) return false;
        i += 4;
      } else {
        return false;
      }
    }
    return true;
  }

  static String _decodeUtf16Le(List<int> bytes) {
    final result = StringBuffer();
    for (int i = 0; i + 1 < bytes.length; i += 2) {
      result.writeCharCode(bytes[i] | (bytes[i + 1] << 8));
    }
    return result.toString();
  }

  static String _decodeUtf16Be(List<int> bytes) {
    final result = StringBuffer();
    for (int i = 0; i + 1 < bytes.length; i += 2) {
      result.writeCharCode((bytes[i] << 8) | bytes[i + 1]);
    }
    return result.toString();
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
