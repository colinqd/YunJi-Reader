import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:charset_converter/charset_converter.dart';
import 'package:logging/logging.dart';
import 'package:xml/xml.dart';

import '../../models/book.dart' show BookFormat;
import '../../models/reader_content.dart';

final _logger = Logger('DocxReader');

/// DOCX 文档解析器（Office Open XML 格式，本质为 zip 压缩包）
/// 同时支持旧版 .doc 文件（OLE 复合文档）的尽力解析
class DocxReader {
  static Future<ReaderBook> parse(String filePath, {required String bookId}) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        throw FileNotFoundException(filePath);
      }

      final ext = filePath.toLowerCase();
      String content;

      if (ext.endsWith('.docx')) {
        content = await _readDocx(file);
      } else if (ext.endsWith('.doc')) {
        content = await _readDocLegacy(file);
      } else {
        content = await _readDocx(file); // 兜底按 docx 试
      }

      if (content.isEmpty) {
        return _emptyBook(filePath, bookId);
      }

      // 分割章节
      final chapters = _splitChapters(content);
      if (chapters.isEmpty) {
        chapters.add(MapEntry('全文', content));
      }

      // 转换 ReaderChapter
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
        format: ext.endsWith('.doc') ? BookFormat.docx : BookFormat.docx,
        chapters: readerChapters,
        toc: tocItems,
        totalPages: estimatedPage - 1,
        filePath: filePath,
      );
    } catch (e, st) {
      _logger.severe('DOCX/DOC parsing failed: $filePath', e, st);
      return _emptyBook(filePath, bookId);
    }
  }

  static ReaderBook _emptyBook(String filePath, String bookId) {
    return ReaderBook(
      bookId: bookId,
      title: _fileNameToTitle(filePath),
      author: 'Unknown',
      format: BookFormat.docx,
      chapters: [],
      toc: [],
      totalPages: 0,
      filePath: filePath,
    );
  }

  /// 解析 .docx（zip + XML）
  static Future<String> _readDocx(File file) async {
    final bytes = await file.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    final buffer = StringBuffer();
    bool isFirstParagraph = true;

    // 遍历 word/document.xml 提取所有 <w:p> 段落
    for (final entry in archive) {
      if (!entry.isFile) continue;
      final name = entry.name.toLowerCase();
      if (name == 'word/document.xml' || name == 'word/document2.xml') {
        final xmlBytes = entry.content as List<int>;
        final xmlString = await CharsetConverter.decode('utf-8', Uint8List.fromList(xmlBytes))
            ?? String.fromCharCodes(xmlBytes);

        try {
          final document = XmlDocument.parse(xmlString);
          // 取所有段落
          for (final para in document.findAllElements('w:p')) {
            final paraText = _extractParagraphText(para);
            if (paraText.isEmpty) {
              if (!isFirstParagraph) buffer.write('\n');
            } else {
              buffer.write(paraText);
              buffer.write('\n');
            }
            isFirstParagraph = false;
          }
        } catch (e) {
          _logger.warning('XML parse failed, fallback to regex', e);
          // XML 解析失败时回退到简单正则
          final text = _extractTextByRegex(xmlString);
          buffer.write(text);
        }
        break;
      }
    }

    return buffer.toString().trim();
  }

  /// 提取段落纯文本（按 <w:p> 内部的 <w:t> 拼接）
  static String _extractParagraphText(XmlElement para) {
    final buffer = StringBuffer();
    // 合并所有 w:t 节点
    for (final t in para.descendantElements.where((e) => e.name.local == 't')) {
      buffer.write(t.innerText);
    }
    // 检测标题样式
    final pStyle = para.findElements('w:pPr').firstOrNull
        ?.findElements('w:pStyle').firstOrNull
        ?.getAttribute('w:val');
    if (pStyle != null &&
        (pStyle.toLowerCase().contains('heading') ||
            pStyle.toLowerCase().contains('title'))) {
      return '[标题] ${buffer.toString().trim()}';
    }
    return buffer.toString();
  }

  /// 正则兜底：匹配所有 <w:t...>...</w:t>
  static String _extractTextByRegex(String xml) {
    final buffer = StringBuffer();
    final pattern = RegExp(r'<w:t[^>]*>([^<]*)</w:t>', multiLine: true);
    for (final m in pattern.allMatches(xml)) {
      final t = m.group(1);
      if (t != null && t.isNotEmpty) {
        buffer.write(_unescapeXml(t));
        buffer.write(' ');
      }
    }
    return buffer.toString();
  }

  static String _unescapeXml(String s) {
    return s
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'");
  }

  /// 解析旧版 .doc（OLE 复合文档）
  /// .doc 文件结构复杂（OLE2），但通常包含可读的 UTF-16 LE 文本流
  /// 这里使用尽力解析：尝试按 UTF-16 LE 提取可读文本
  static Future<String> _readDocLegacy(File file) async {
    final bytes = await file.readAsBytes();

    // OLE 头：D0 CF 11 E0 A1 B1 1A E1
    if (bytes.length < 8) return '';
    final isOle = bytes[0] == 0xD0 &&
        bytes[1] == 0xCF &&
        bytes[2] == 0x11 &&
        bytes[3] == 0xE0;
    if (!isOle) {
      // 不是 OLE，尝试按纯文本读取
      return await _readDocAsText(bytes);
    }

    // OLE 复合文档：尝试用多种方式提取文本
    // 方法 1: 搜索 WordDocument 流中的 UTF-16 LE 文本
    final result = _extractFromOleStream(bytes);

    if (result.isNotEmpty) {
      return result;
    }

    // 方法 2: 尝试按 GBK 解码
    try {
      return await CharsetConverter.decode('GB18030', Uint8List.fromList(bytes)) ?? '';
    } catch (_) {}

    return '';
  }

  /// 从 OLE 字节流中提取 UTF-16 LE 文本
  static String _extractFromOleStream(List<int> bytes) {
    final buffer = StringBuffer();
    int i = 0;
    // 跳过 OLE 头 (512 字节)
    final startOffset = bytes.length > 512 ? 512 : 0;
    i = startOffset;

    while (i + 1 < bytes.length) {
      // UTF-16 LE: 查找连续的可打印字符（ASCII 范围 0x20-0x7E, 0x09-0x0D, 中文 0x4E00-0x9FFF）
      final low = bytes[i];
      final high = bytes[i + 1];
      final code = low | (high << 8);

      if (code == 0x0A || code == 0x0D) {
        // 换行
        if (buffer.isNotEmpty) buffer.write('\n');
        i += 2;
      } else if ((code >= 0x20 && code <= 0x7E) ||
          (code >= 0x4E00 && code <= 0x9FFF) ||
          (code >= 0x3000 && code <= 0x303F) ||
          (code >= 0xFF00 && code <= 0xFFEF) ||
          code == 0x09 ||
          code == 0x0C) {
        // 可打印字符
        buffer.writeCharCode(code);
        i += 2;
      } else if (code < 0x20 || (code >= 0x7F && code < 0x4E00)) {
        // 控制字符或非可打印 - 分段
        if (buffer.isNotEmpty && buffer.toString().endsWith('') == false) {
          // 如果累积了 5+ 字符，认为是一段文本
          if (buffer.length > 5) buffer.write('\n');
        }
        i += 2;
      } else {
        i += 2;
      }

      // 限制最大提取量
      if (buffer.length > 5000000) break; // 5MB
    }

    return buffer.toString();
  }

  /// 将字节按文本方式读取
  static Future<String> _readDocAsText(List<int> bytes) async {
    try {
      return await CharsetConverter.decode('utf-8', Uint8List.fromList(bytes)) ?? '';
    } catch (_) {
      try {
        return await CharsetConverter.decode('GB18030', Uint8List.fromList(bytes)) ?? '';
      } catch (_) {
        return String.fromCharCodes(bytes.where((b) => b < 0x80));
      }
    }
  }

  /// 按章节标记分割文本
  static List<MapEntry<String, String>> _splitChapters(String content) {
    final chapters = <MapEntry<String, String>>[];

    final chapterPatterns = [
      RegExp(r'^第[一二三四五六七八九十百千万零\d]+[章节回卷集部篇]', multiLine: true),
      RegExp(r'^Chapter\s+\d+', caseSensitive: false, multiLine: true),
      RegExp(r'^卷[一二三四五六七八九十百千万零\d]+', multiLine: true),
      RegExp(r'^\[标题\].+', multiLine: true),
    ];

    final matches = <RegExpMatch>[];
    for (final pattern in chapterPatterns) {
      matches.addAll(pattern.allMatches(content));
    }

    if (matches.isEmpty) return chapters;

    matches.sort((a, b) => a.start.compareTo(b.start));

    for (int i = 0; i < matches.length; i++) {
      final match = matches[i];
      final title = match.group(0)?.trim() ?? 'Chapter ${i + 1}';
      final start = match.start;
      final end = i + 1 < matches.length ? matches[i + 1].start : content.length;
      final chapterContent = content.substring(start, end).trim();
      chapters.add(MapEntry(title, chapterContent));
    }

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
        if (buffer.isNotEmpty) buffer.write(' ');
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
