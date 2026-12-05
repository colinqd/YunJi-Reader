import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../models/book.dart' show BookFormat;
import '../../models/reader_content.dart';
import 'book_file_meta.dart';
import 'reader_exception.dart';

/// FB2（FictionBook 2.0，XML 格式）阅读引擎。
///
/// 纯 Dart 实现：自行处理 UTF-8/UTF-16/windows-1251 编码，解析元数据、封面与正文。
class Fb2Reader {
  static const String _xlinkNs = 'http://www.w3.org/1999/xlink';

  /// 解析为统一阅读内容模型。
  static Future<ReaderBook> parse(String filePath, {required String bookId}) async {
    final bytes = await File(filePath).readAsBytes();
    final text = _decode(bytes);
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(text);
    } on XmlException {
      throw const ReaderFormatException('无法解析 FB2 文件（XML 格式错误）');
    }

    final meta = _readMeta(doc);
    final body = _mainBody(doc);
    if (body == null) {
      throw const ReaderFormatException('FB2 文件中未找到正文内容');
    }

    final chapters = <ReaderChapter>[];
    final toc = <ReaderTocItem>[];
    int estimatedPage = 1;

    final sections = body.childElements
        .where((e) => e.name.local.toLowerCase() == 'section')
        .toList(growable: false);

    if (sections.isEmpty) {
      // 没有 section 时把整个 body 当作一章。
      final paragraphs = <ReaderParagraph>[];
      _walkSection(body, paragraphs);
      if (paragraphs.isEmpty) {
        throw const ReaderFormatException('FB2 文件中未找到正文内容');
      }
      final title = meta.title ?? _fileNameToTitle(filePath);
      chapters.add(ReaderChapter(id: 'ch_0', title: title, paragraphs: paragraphs));
      toc.add(ReaderTocItem(id: 'ch_0', title: title, pageNumber: 1, chapterIndex: 0));
      estimatedPage = _estimatePages(paragraphs) + 1;
    } else {
      for (var i = 0; i < sections.length; i++) {
        final section = sections[i];
        final paragraphs = <ReaderParagraph>[];
        _walkSection(section, paragraphs);
        if (paragraphs.isEmpty) continue;

        final chapterTitle = _sectionTitle(section).trim();
        final title = chapterTitle.isEmpty ? '第 ${i + 1} 章' : chapterTitle;
        final chapterId = 'ch_$i';
        chapters.add(ReaderChapter(id: chapterId, title: title, paragraphs: paragraphs));
        toc.add(ReaderTocItem(
          id: chapterId,
          title: title,
          pageNumber: estimatedPage,
          chapterIndex: i,
        ));
        estimatedPage += _estimatePages(paragraphs);
      }
    }

    if (chapters.isEmpty) {
      throw const ReaderFormatException('FB2 文件中未找到正文内容');
    }

    return ReaderBook(
      bookId: bookId,
      title: meta.title ?? _fileNameToTitle(filePath),
      author: meta.author ?? 'Unknown Author',
      format: BookFormat.fb2,
      chapters: chapters,
      toc: toc,
      totalPages: estimatedPage.clamp(1, 999999),
      filePath: filePath,
    );
  }

  /// 只读取元数据与封面字节，供导入阶段使用。
  static Future<BookFileMeta> inspect(String filePath) async {
    final bytes = await File(filePath).readAsBytes();
    final text = _decode(bytes);
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(text);
    } on XmlException {
      return const BookFileMeta();
    }
    return _readMeta(doc);
  }

  // ---------------------------------------------------------------------------
  // 元数据
  // ---------------------------------------------------------------------------

  static BookFileMeta _readMeta(XmlDocument doc) {
    final description = _firstLocal(doc.rootElement, 'description');
    String? title;
    String? author;
    String? language;
    String? annotation;
    String? publisher;
    String? isbn;

    if (description != null) {
      final titleInfo = _firstLocal(description, 'title-info');
      if (titleInfo != null) {
        title = _firstText(titleInfo, 'book-title');
        language = _firstText(titleInfo, 'lang');
        annotation = _firstText(titleInfo, 'annotation');
        final authorElement = _firstLocal(titleInfo, 'author');
        if (authorElement != null) {
          final first = _firstText(authorElement, 'first-name');
          final middle = _firstText(authorElement, 'middle-name');
          final last = _firstText(authorElement, 'last-name');
          final nickname = _firstText(authorElement, 'nickname');
          final parts = [first, middle, last].whereType<String>().where((e) => e.isNotEmpty);
          author = parts.isNotEmpty
              ? parts.join(' ')
              : (nickname != null && nickname.isNotEmpty ? nickname : null);
        }
      }
      final publishInfo = _firstLocal(description, 'publish-info');
      if (publishInfo != null) {
        publisher = _firstText(publishInfo, 'publisher');
        isbn = _firstText(publishInfo, 'isbn');
      }
    }

    return BookFileMeta(
      title: title,
      author: author,
      description: annotation,
      publisher: publisher,
      isbn: isbn,
      language: language,
      coverBytes: _findCoverBytes(doc),
    );
  }

  static Uint8List? _findCoverBytes(XmlDocument doc) {
    final coverpage = _firstLocal(doc.rootElement, 'coverpage');
    String? href;
    if (coverpage != null) {
      for (final image in coverpage.descendantElements) {
        if (image.name.local.toLowerCase() != 'image') continue;
        href = image.getAttribute('l:href') ??
            image.getAttribute('href', namespace: _xlinkNs) ??
            image.getAttribute('href');
        if (href != null) break;
      }
    }
    if (href == null) {
      // 有些文件直接在主 body/description 里挂 image。
      final image = _firstLocal(doc.rootElement, 'image');
      if (image != null) {
        href = image.getAttribute('l:href') ??
            image.getAttribute('href', namespace: _xlinkNs) ??
            image.getAttribute('href');
      }
    }
    if (href == null) return null;

    final id = href.startsWith('#') ? href.substring(1) : href;
    for (final binary in doc.rootElement.descendantElements) {
      if (binary.name.local.toLowerCase() != 'binary') continue;
      if (binary.getAttribute('id') != id) continue;
      final raw = binary.innerText.replaceAll(RegExp(r'\s+'), '');
      if (raw.isEmpty) return null;
      try {
        return base64Decode(raw);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // 正文
  // ---------------------------------------------------------------------------

  /// 选择主正文：跳过 name 为 notes/comments 的 body。
  static XmlElement? _mainBody(XmlDocument doc) {
    final bodies = doc.rootElement.childElements
        .where((e) => e.name.local.toLowerCase() == 'body')
        .toList(growable: false);
    for (final body in bodies) {
      final name = (body.getAttribute('name') ?? '').toLowerCase();
      if (name != 'notes' && name != 'comments') return body;
    }
    return bodies.isEmpty ? null : bodies.first;
  }

  static String _sectionTitle(XmlElement section) {
    for (final child in section.childElements) {
      if (child.name.local.toLowerCase() == 'title') {
        return _flattenText(child);
      }
    }
    return '';
  }

  static void _walkSection(XmlElement section, List<ReaderParagraph> out) {
    for (final child in section.childElements) {
      final local = child.name.local.toLowerCase();
      switch (local) {
        case 'title':
          // 章节标题单独处理，正文里不再重复。
          break;
        case 'section':
          // 嵌套小节：标题转小标题段落，再递归内容。
          final subtitle = _sectionTitle(child).trim();
          if (subtitle.isNotEmpty) {
            out.add(ReaderParagraph(text: subtitle, style: ParagraphStyle.heading3));
          }
          _walkSection(child, out);
        case 'p':
        case 'v':
          _addText(child, out, ParagraphStyle.body);
        case 'subtitle':
          _addText(child, out, ParagraphStyle.heading3);
        case 'epigraph':
        case 'cite':
          _walkInline(child, out, ParagraphStyle.quote);
        case 'poem':
        case 'stanza':
          _walkInline(child, out, ParagraphStyle.body);
        case 'empty-line':
        case 'image':
        case 'annotation':
          break;
        default:
          _walkInline(child, out, ParagraphStyle.body);
      }
    }
  }

  static void _walkInline(
    XmlElement element,
    List<ReaderParagraph> out,
    ParagraphStyle style,
  ) {
    for (final child in element.childElements) {
      final local = child.name.local.toLowerCase();
      switch (local) {
        case 'p':
        case 'v':
        case 'text-author':
          _addText(child, out, style);
        case 'subtitle':
          _addText(child, out, ParagraphStyle.heading3);
        case 'empty-line':
        case 'image':
          break;
        default:
          _walkInline(child, out, style);
      }
    }
  }

  static void _addText(XmlElement element, List<ReaderParagraph> out, ParagraphStyle style) {
    final text = _flattenText(element);
    if (text.isEmpty) return;
    out.add(ReaderParagraph(text: text, style: style));
  }

  /// 递归拼接元素内所有文本并规整空白。
  static String _flattenText(XmlElement element) {
    final buffer = StringBuffer();
    void visit(XmlNode node) {
      for (final child in node.children) {
        if (child is XmlText) {
          buffer.write(child.value);
        } else if (child is XmlElement) {
          if (child.name.local.toLowerCase() == 'image') continue;
          visit(child);
        }
      }
    }

    visit(element);
    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  // ---------------------------------------------------------------------------
  // 工具
  // ---------------------------------------------------------------------------

  static XmlElement? _firstLocal(XmlElement root, String local) {
    for (final element in root.descendantElements) {
      if (element.name.local.toLowerCase() == local) return element;
    }
    return null;
  }

  static String? _firstText(XmlElement root, String local) {
    final element = _firstLocal(root, local);
    if (element == null) return null;
    final text = _flattenText(element);
    return text.isEmpty ? null : text;
  }

  static int _estimatePages(List<ReaderParagraph> paragraphs) {
    final charCount = paragraphs.fold<int>(0, (sum, p) => sum + p.text.length);
    return (charCount / 800).ceil().clamp(1, 9999);
  }

  static String _fileNameToTitle(String filePath) {
    final name = filePath.split(Platform.pathSeparator).last;
    return name.replaceAll(RegExp(r'\.\w+$'), '').trim();
  }

  /// 解码字节：BOM → XML 声明里的 encoding → 回退容错 UTF-8。
  static String _decode(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      return utf8.decode(bytes.sublist(3), allowMalformed: true);
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return _decodeUtf16(bytes.sublist(2), littleEndian: true);
    }
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return _decodeUtf16(bytes.sublist(2), littleEndian: false);
    }

    final headLength = bytes.length < 256 ? bytes.length : 256;
    final head = latin1.decode(bytes.sublist(0, headLength));
    final match = RegExp(r'''encoding\s*=\s*["']([^"']+)''').firstMatch(head);
    final encoding = match?.group(1)?.toLowerCase();
    if (encoding == 'windows-1251' || encoding == 'cp1251') {
      return _decodeCp1251(bytes);
    }
    if (encoding == 'utf-16') {
      return _decodeUtf16(bytes, littleEndian: true);
    }
    if (encoding == 'utf-16le') {
      return _decodeUtf16(bytes, littleEndian: true);
    }
    if (encoding == 'utf-16be') {
      return _decodeUtf16(bytes, littleEndian: false);
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  static String _decodeUtf16(Uint8List bytes, {required bool littleEndian}) {
    final codes = <int>[];
    for (var i = 0; i + 1 < bytes.length; i += 2) {
      final low = littleEndian ? bytes[i] : bytes[i + 1];
      final high = littleEndian ? bytes[i + 1] : bytes[i];
      codes.add((high << 8) | low);
    }
    return String.fromCharCodes(codes);
  }

  static String _decodeCp1251(Uint8List bytes) {
    final codes = <int>[];
    for (final b in bytes) {
      if (b < 0x80) {
        codes.add(b);
      } else if (b < 0xC0) {
        codes.add(_cp1251High[b - 0x80]);
      } else {
        codes.add(0x0410 + (b - 0xC0));
      }
    }
    return String.fromCharCodes(codes);
  }

  /// windows-1251 中 0x80–0xBF 的 Unicode 映射。
  static const List<int> _cp1251High = [
    0x0402, 0x0403, 0x201A, 0x0453, 0x201E, 0x2026, 0x2020, 0x2021, //
    0x20AC, 0x2030, 0x0409, 0x2039, 0x040A, 0x040C, 0x040B, 0x040F, //
    0x0452, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, //
    0x0098, 0x2122, 0x0459, 0x203A, 0x045A, 0x045C, 0x045B, 0x045F, //
    0x00A0, 0x040E, 0x045E, 0x0408, 0x00A4, 0x0490, 0x00A6, 0x00A7, //
    0x0401, 0x00A9, 0x0404, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x0407, //
    0x00B0, 0x00B1, 0x0406, 0x0456, 0x0491, 0x00B5, 0x00B6, 0x00B7, //
    0x0451, 0x2116, 0x0454, 0x00BB, 0x0458, 0x0405, 0x0455, 0x0457, //
  ];
}
