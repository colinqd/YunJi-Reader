import 'dart:io';

import 'package:epubx/epubx.dart' as epubx;
import 'package:logging/logging.dart';

import '../../models/book.dart' show BookFormat;
import '../../models/reader_content.dart';

final _logger = Logger('EpubReader');

class EpubReader {
  /// 解析 EPUB 文件，返回统一阅读内容模型
  static Future<ReaderBook> parse(String filePath, {required String bookId}) async {
    final bytes = await File(filePath).readAsBytes();
    final epub = await epubx.EpubReader.readBook(bytes);

    // 提取标题和作者
    final title = epub.Title ?? _fileNameToTitle(filePath);
    final author = epub.Author ?? 'Unknown Author';

    // 提取章节内容
    final chapters = <ReaderChapter>[];
    final tocItems = <ReaderTocItem>[];
    int estimatedPage = 1;
    int chapterIndex = 0;

    // 使用 EpubBook.Chapters 直接获取章节树
    final epubChapters = epub.Chapters ?? [];
    _flattenChapters(
      epubChapters,
      chapters,
      tocItems,
      ref: estimatedPage,
      indexRef: chapterIndex,
    );

    // 如果没有 Chapters，尝试从 Content.Html 提取
    if (chapters.isEmpty && epub.Content?.Html != null) {
      final htmlItems = epub.Content!.Html!;
      int idx = 0;
      for (final entry in htmlItems.entries) {
        final htmlContent = entry.value.Content;
        if (htmlContent == null || htmlContent.trim().isEmpty) continue;

        final chapterTitle = _hrefToTitle(entry.key);
        final paragraphs = _htmlToParagraphs(htmlContent);
        final charCount = paragraphs.fold<int>(0, (sum, p) => sum + p.text.length);
        final chapterPages = (charCount / 800).ceil().clamp(1, 9999);

        final chapterId = 'ch_$idx';
        chapters.add(ReaderChapter(
          id: chapterId,
          title: chapterTitle,
          paragraphs: paragraphs,
          htmlContent: htmlContent,
        ));

        tocItems.add(ReaderTocItem(
          id: chapterId,
          title: chapterTitle,
          pageNumber: estimatedPage,
          chapterIndex: idx,
        ));

        estimatedPage += chapterPages;
        idx++;
      }
    }

    return ReaderBook(
      bookId: bookId,
      title: title,
      author: author,
      format: BookFormat.epub,
      chapters: chapters,
      toc: tocItems,
      totalPages: (estimatedPage - 1).clamp(1, 999999),
      filePath: filePath,
    );
  }

  /// 递归展平章节树
  static void _flattenChapters(
    List<epubx.EpubChapter> epubChapters,
    List<ReaderChapter> chapters,
    List<ReaderTocItem> tocItems, {
    required int ref,
    required int indexRef,
  }) {
    for (final epubChapter in epubChapters) {
      final chapterTitle = epubChapter.Title ?? 'Chapter ${indexRef + 1}';
      final htmlContent = epubChapter.HtmlContent;

      List<ReaderParagraph> paragraphs;
      if (htmlContent != null && htmlContent.trim().isNotEmpty) {
        paragraphs = _htmlToParagraphs(htmlContent);
      } else {
        paragraphs = [];
      }

      final charCount = paragraphs.fold<int>(0, (sum, p) => sum + p.text.length);
      final chapterPages = (charCount / 800).ceil().clamp(1, 9999);

      final chapterId = 'ch_$indexRef';
      chapters.add(ReaderChapter(
        id: chapterId,
        title: chapterTitle,
        paragraphs: paragraphs,
        htmlContent: htmlContent,
      ));

      tocItems.add(ReaderTocItem(
        id: chapterId,
        title: chapterTitle,
        pageNumber: ref,
        chapterIndex: indexRef,
      ));

      ref += chapterPages;
      indexRef++;

      // 递归处理子章节
      if (epubChapter.SubChapters != null && epubChapter.SubChapters!.isNotEmpty) {
        _flattenChapters(
          epubChapter.SubChapters!,
          chapters,
          tocItems,
          ref: ref,
          indexRef: indexRef,
        );
      }
    }
  }

  /// 从 HTML 提取段落
  static List<ReaderParagraph> _htmlToParagraphs(String html) {
    final paragraphs = <ReaderParagraph>[];

    final blockPattern = RegExp(
      r'<(h[1-6]|p|blockquote|li|div)[^>]*>(.*?)</\1>',
      dotAll: true,
    );

    final matches = blockPattern.allMatches(html);
    if (matches.isEmpty) {
      final text = _stripHtmlTags(html);
      if (text.trim().isNotEmpty) {
        final lines = text.split(RegExp(r'\n\s*\n'));
        for (final line in lines) {
          final trimmed = line.trim();
          if (trimmed.isNotEmpty) {
            paragraphs.add(ReaderParagraph(text: trimmed));
          }
        }
      }
      return paragraphs;
    }

    for (final match in matches) {
      final tag = match.group(1)!.toLowerCase();
      final content = _stripHtmlTags(match.group(2)!).trim();
      if (content.isEmpty) continue;

      ParagraphStyle style = ParagraphStyle.body;
      switch (tag) {
        case 'h1':
          style = ParagraphStyle.heading1;
        case 'h2':
          style = ParagraphStyle.heading2;
        case 'h3':
          style = ParagraphStyle.heading3;
        case 'blockquote':
          style = ParagraphStyle.quote;
        case 'li':
          style = ParagraphStyle.list;
      }

      paragraphs.add(ReaderParagraph(text: content, style: style));
    }

    return paragraphs;
  }

  static String _stripHtmlTags(String html) {
    return html
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .trim();
  }

  static String _fileNameToTitle(String filePath) {
    final name = filePath.split(Platform.pathSeparator).last;
    return name.replaceAll(RegExp(r'\.\w+$'), '').trim();
  }

  static String _hrefToTitle(String href) {
    return href
        .split('/')
        .last
        .replaceAll(RegExp(r'\.\w+$'), '')
        .replaceAll(RegExp(r'[-_]'), ' ')
        .trim();
  }
}
