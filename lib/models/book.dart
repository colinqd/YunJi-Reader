import 'package:drift/drift.dart' show Value;

import '../core/database/database.dart' show Book, BooksCompanion;
import '../core/database/tables.dart' as tables show BookFormat, ImportStatus;

enum BookFormat {
  epub,
  pdf,
  mobi,
  azw3,
  txt,
  fb2,
  djvu,
  comic,
  docx,
  markdown,
  html,
  image,
  audio,
  unknown;

  static BookFormat fromValue(int value) {
    switch (value) {
      case 0:
        return BookFormat.epub;
      case 1:
        return BookFormat.pdf;
      case 2:
        return BookFormat.mobi;
      case 3:
        return BookFormat.azw3;
      case 4:
        return BookFormat.txt;
      case 5:
        return BookFormat.fb2;
      case 6:
        return BookFormat.djvu;
      case 7:
        return BookFormat.comic;
      case 8:
        return BookFormat.docx;
      case 9:
        return BookFormat.markdown;
      case 10:
        return BookFormat.html;
      case 11:
        return BookFormat.image;
      case 12:
        return BookFormat.audio;
      default:
        return BookFormat.unknown;
    }
  }

  String get displayName {
    switch (this) {
      case BookFormat.epub:
        return 'EPUB';
      case BookFormat.pdf:
        return 'PDF';
      case BookFormat.mobi:
        return 'MOBI';
      case BookFormat.azw3:
        return 'AZW3';
      case BookFormat.txt:
        return 'TXT';
      case BookFormat.fb2:
        return 'FB2';
      case BookFormat.djvu:
        return 'DJVU';
      case BookFormat.comic:
        return 'Comic';
      case BookFormat.docx:
        return 'DOCX';
      case BookFormat.markdown:
        return 'Markdown';
      case BookFormat.html:
        return 'HTML';
      case BookFormat.image:
        return 'Image';
      case BookFormat.audio:
        return 'Audio';
      case BookFormat.unknown:
        return 'Unknown';
    }
  }
}

class BookUiModel {
  final String id;
  final String title;
  final String author;
  final String? description;
  final String? publisher;
  final String? isbn;
  final String language;
  final BookFormat format;
  final String filePath;
  final int fileSize;
  final String fileHash;
  final String? coverPath;
  final int? pageCount;
  final int currentPage;
  final double readingProgress;
  final DateTime? lastReadAt;
  final DateTime addedAt;
  final DateTime modifiedAt;
  final DateTime? publishedAt;
  final int rating;
  final int readCount;
  final bool isFavorite;
  final int importStatus;
  final String? importSessionId;
  final bool isIndexed;
  final String? fileUri;
  final String? txtEncoding;

  /// 音频断点续播位置（毫秒）
  final int audioPositionMs;

  const BookUiModel({
    required this.id,
    required this.title,
    required this.author,
    this.description,
    this.publisher,
    this.isbn,
    required this.language,
    required this.format,
    required this.filePath,
    required this.fileSize,
    required this.fileHash,
    this.coverPath,
    this.pageCount,
    required this.currentPage,
    required this.readingProgress,
    this.lastReadAt,
    required this.addedAt,
    required this.modifiedAt,
    this.publishedAt,
    required this.rating,
    required this.readCount,
    required this.isFavorite,
    required this.importStatus,
    this.importSessionId,
    required this.isIndexed,
    this.fileUri,
    this.txtEncoding,
    this.audioPositionMs = 0,
  });

  factory BookUiModel.fromTable(Book book) {
    return BookUiModel(
      id: book.id,
      title: book.title,
      author: book.author ?? 'Unknown Author',
      description: book.description,
      publisher: book.publisher,
      isbn: book.isbn,
      language: book.language,
      format: BookFormat.fromValue(book.format.value),
      filePath: book.filePath,
      fileSize: book.fileSize,
      fileHash: book.fileHash,
      coverPath: book.coverPath,
      pageCount: book.pageCount,
      currentPage: book.currentPage,
      readingProgress: book.readingProgress,
      lastReadAt: book.lastReadAt,
      addedAt: book.addedAt,
      modifiedAt: book.modifiedAt,
      publishedAt: book.publishedAt,
      rating: book.rating,
      readCount: book.readCount,
      isFavorite: book.isFavorite,
      importStatus: book.importStatus.value,
      importSessionId: book.importSessionId,
      isIndexed: book.isIndexed,
      fileUri: book.fileUri,
      txtEncoding: book.txtEncoding,
      audioPositionMs: book.audioPositionMs,
    );
  }

  BooksCompanion toCompanion() {
    return BooksCompanion(
      id: Value(id),
      title: Value(title),
      author: Value(author),
      description: Value.absentIfNull(description),
      publisher: Value.absentIfNull(publisher),
      isbn: Value.absentIfNull(isbn),
      language: Value(language),
      format: Value(tables.BookFormat.values.firstWhere((e) => e.value == format.index)),
      filePath: Value(filePath),
      fileSize: Value(fileSize),
      fileHash: Value(fileHash),
      coverPath: Value.absentIfNull(coverPath),
      pageCount: Value.absentIfNull(pageCount),
      currentPage: Value(currentPage),
      readingProgress: Value(readingProgress),
      lastReadAt: Value.absentIfNull(lastReadAt),
      addedAt: Value(addedAt),
      modifiedAt: Value(modifiedAt),
      publishedAt: Value.absentIfNull(publishedAt),
      rating: Value(rating),
      readCount: Value(readCount),
      isFavorite: Value(isFavorite),
      importStatus: Value(tables.ImportStatus.values.firstWhere((e) => e.value == importStatus)),
      importSessionId: Value.absentIfNull(importSessionId),
      isIndexed: Value(isIndexed),
      fileUri: Value.absentIfNull(fileUri),
      txtEncoding: Value.absentIfNull(txtEncoding),
      audioPositionMs: Value(audioPositionMs),
    );
  }

  String get formatDisplayName => format.displayName;

  /// 是否可用 TTS 朗读（PDF 需 OCR，本期不纳入播放列表）
  bool get isTtsReadable =>
      format == BookFormat.txt ||
      format == BookFormat.epub ||
      format == BookFormat.docx ||
      format == BookFormat.fb2 ||
      format == BookFormat.mobi ||
      format == BookFormat.azw3 ||
      format == BookFormat.markdown ||
      format == BookFormat.html;

  /// 是否可加入播放列表：音频直接播放，文本书用 TTS 朗读
  bool get supportsPlaylist => format == BookFormat.audio || isTtsReadable;

  String get fileSizeDisplay {
    if (fileSize < 1024) return '$fileSize B';
    if (fileSize < 1024 * 1024) return '${(fileSize / 1024).toStringAsFixed(1)} KB';
    return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  double get progressPercent => readingProgress * 100;

  BookUiModel copyWith({
    String? id,
    String? title,
    String? author,
    String? description,
    String? publisher,
    String? isbn,
    String? language,
    BookFormat? format,
    String? filePath,
    int? fileSize,
    String? fileHash,
    String? coverPath,
    int? pageCount,
    int? currentPage,
    double? readingProgress,
    DateTime? lastReadAt,
    DateTime? addedAt,
    DateTime? modifiedAt,
    DateTime? publishedAt,
    int? rating,
    int? readCount,
    bool? isFavorite,
    int? importStatus,
    String? importSessionId,
    bool? isIndexed,
    String? fileUri,
    String? txtEncoding,
    int? audioPositionMs,
  }) {
    return BookUiModel(
      id: id ?? this.id,
      title: title ?? this.title,
      author: author ?? this.author,
      description: description ?? this.description,
      publisher: publisher ?? this.publisher,
      isbn: isbn ?? this.isbn,
      language: language ?? this.language,
      format: format ?? this.format,
      filePath: filePath ?? this.filePath,
      fileSize: fileSize ?? this.fileSize,
      fileHash: fileHash ?? this.fileHash,
      coverPath: coverPath ?? this.coverPath,
      pageCount: pageCount ?? this.pageCount,
      currentPage: currentPage ?? this.currentPage,
      readingProgress: readingProgress ?? this.readingProgress,
      lastReadAt: lastReadAt ?? this.lastReadAt,
      addedAt: addedAt ?? this.addedAt,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      publishedAt: publishedAt ?? this.publishedAt,
      rating: rating ?? this.rating,
      readCount: readCount ?? this.readCount,
      isFavorite: isFavorite ?? this.isFavorite,
      importStatus: importStatus ?? this.importStatus,
      importSessionId: importSessionId ?? this.importSessionId,
      isIndexed: isIndexed ?? this.isIndexed,
      fileUri: fileUri ?? this.fileUri,
      txtEncoding: txtEncoding ?? this.txtEncoding,
      audioPositionMs: audioPositionMs ?? this.audioPositionMs,
    );
  }
}