import '../models/book.dart' show BookFormat;

/// 段落样式
enum ParagraphStyle {
  heading1,
  heading2,
  heading3,
  body,
  quote,
  code,
  list,
}

/// 段落
class ReaderParagraph {
  final String text;
  final ParagraphStyle style;

  const ReaderParagraph({
    required this.text,
    this.style = ParagraphStyle.body,
  });
}

/// 目录项
class ReaderTocItem {
  final String id;
  final String title;
  final int pageNumber;
  final int chapterIndex;

  const ReaderTocItem({
    required this.id,
    required this.title,
    required this.pageNumber,
    required this.chapterIndex,
  });
}

/// 章节
class ReaderChapter {
  final String id;
  final String title;
  final List<ReaderParagraph> paragraphs;
  final String? htmlContent;
  final int? originalPageNumber;

  const ReaderChapter({
    required this.id,
    required this.title,
    required this.paragraphs,
    this.htmlContent,
    this.originalPageNumber,
  });
}

/// 阅读模式
enum ReaderMode {
  reflow,
  original,
  /// OCR 识别后重新排版的模式：底层不再使用 PDF/图片原始位图，
  /// 而是使用 OCR 引擎从图片中识别出的可重排文本。
  ocrReflow,
}

/// 统一阅读内容模型
class ReaderBook {
  final String bookId;
  final String title;
  final String author;
  final BookFormat format;
  final List<ReaderChapter> chapters;
  final List<ReaderTocItem> toc;
  final int totalPages;
  final ReaderMode mode;
  final String? filePath;

  /// 漫画等「图片序列」格式按阅读顺序排列的本地图片路径。
  /// 文本/PDF 格式为 null。
  final List<String>? pageImagePaths;

  const ReaderBook({
    required this.bookId,
    required this.title,
    required this.author,
    required this.format,
    required this.chapters,
    required this.toc,
    required this.totalPages,
    this.mode = ReaderMode.reflow,
    this.filePath,
    this.pageImagePaths,
  });

  /// 是否是按页图片序列（漫画）。
  bool get hasPageImages => pageImagePaths?.isNotEmpty ?? false;

  /// 将所有章节段落展平为单一列表（用于滚动模式）
  List<ReaderParagraph> get allParagraphs {
    final result = <ReaderParagraph>[];
    for (final chapter in chapters) {
      result.add(ReaderParagraph(
        text: chapter.title,
        style: ParagraphStyle.heading1,
      ));
      result.addAll(chapter.paragraphs);
    }
    return result;
  }

  /// 计算每章起始页码
  List<int> get chapterStartPages {
    final pages = <int>[];
    int currentPage = 1;
    for (final chapter in chapters) {
      pages.add(currentPage);
      // 粗略估算：每页约 800 字符（中文）或 20 行
      final charCount = chapter.paragraphs.fold<int>(
        0,
        (sum, p) => sum + p.text.length,
      );
      final chapterPages = (charCount / 800).ceil().clamp(1, 9999);
      currentPage += chapterPages;
    }
    return pages;
  }
}
