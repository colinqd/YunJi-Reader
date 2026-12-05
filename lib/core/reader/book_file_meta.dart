import 'dart:typed_data';

/// 导入阶段从各格式解析出的元数据与封面原始字节。
///
/// 让导入器无需直接依赖各解析包的内部类型。
final class BookFileMeta {
  final String? title;
  final String? author;
  final String? description;
  final String? publisher;
  final String? isbn;
  final String? language;
  final int? pageCount;
  final Uint8List? coverBytes;

  const BookFileMeta({
    this.title,
    this.author,
    this.description,
    this.publisher,
    this.isbn,
    this.language,
    this.pageCount,
    this.coverBytes,
  });
}
