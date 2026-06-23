import 'dart:io';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:pdfx/pdfx.dart' as pdfx;

import '../../models/book.dart' show BookFormat;
import '../../models/reader_content.dart';

final _logger = Logger('PdfTextExtractor');

class PdfTextExtractor {
  /// 解析 PDF 文件，返回阅读内容模型
  /// pdfx 仅支持渲染为图片，不支持文本提取
  /// 因此 PDF 阅读器将以原版模式（图片渲染）为主
  static Future<ReaderBook> parse(String filePath, {required String bookId}) async {
    int totalPages = 0;
    final chapters = <ReaderChapter>[];
    final tocItems = <ReaderTocItem>[];

    try {
      final pdfDoc = await pdfx.PdfDocument.openFile(filePath);
      totalPages = pdfDoc.pagesCount;

      // PDF 按页组织，每页作为一章
      for (int i = 1; i <= totalPages; i++) {
        final chapterId = 'page_$i';
        chapters.add(ReaderChapter(
          id: chapterId,
          title: '第 $i 页',
          paragraphs: [
            ReaderParagraph(
              text: '第 $i 页 / 共 $totalPages 页',
              style: ParagraphStyle.heading3,
            ),
          ],
          originalPageNumber: i,
        ));

        tocItems.add(ReaderTocItem(
          id: chapterId,
          title: '第 $i 页',
          pageNumber: i,
          chapterIndex: i - 1,
        ));
      }

      pdfDoc.close();
    } catch (e, st) {
      _logger.severe('PDF parsing failed: $filePath', e, st);
    }

    if (chapters.isEmpty) {
      return ReaderBook(
        bookId: bookId,
        title: _fileNameToTitle(filePath),
        author: 'Unknown',
        format: BookFormat.pdf,
        chapters: [],
        toc: [],
        totalPages: 0,
        filePath: filePath,
      );
    }

    return ReaderBook(
      bookId: bookId,
      title: _fileNameToTitle(filePath),
      author: 'Unknown',
      format: BookFormat.pdf,
      chapters: chapters,
      toc: tocItems,
      totalPages: totalPages,
      mode: ReaderMode.original,
      filePath: filePath,
    );
  }

  /// 渲染 PDF 指定页为图片
  static Future<Uint8List?> renderPage(String filePath, int pageNumber, {
    double width = 1080,
    double? height,
  }) async {
    try {
      final pdfDoc = await pdfx.PdfDocument.openFile(filePath);
      final page = await pdfDoc.getPage(pageNumber);

      // 按比例计算高度
      final pageHeight = height ?? (width * page.height / page.width);

      final pageImage = await page.render(
        width: width,
        height: pageHeight,
        format: pdfx.PdfPageImageFormat.png,
      );

      await page.close();
      await pdfDoc.close();

      return pageImage?.bytes;
    } catch (e) {
      _logger.warning('PDF render failed for page $pageNumber: $e');
      return null;
    }
  }

  /// 获取 PDF 文档信息（简化版，仅返回页数）
  static Future<int?> getPageCount(String filePath) async {
    try {
      final pdfDoc = await pdfx.PdfDocument.openFile(filePath);
      final count = pdfDoc.pagesCount;
      await pdfDoc.close();
      return count;
    } catch (e) {
      _logger.warning('PDF page count failed: $e');
      return null;
    }
  }

  static String _fileNameToTitle(String filePath) {
    final name = filePath.split(Platform.pathSeparator).last;
    return name.replaceAll(RegExp(r'\.\w+$'), '').trim();
  }
}
