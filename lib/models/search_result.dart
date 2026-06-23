import 'package:freezed_annotation/freezed_annotation.dart';

import 'book.dart' show BookFormat;

part 'search_result.freezed.dart';
part 'search_result.g.dart';

@freezed
class SearchResult with _$SearchResult {
  const factory SearchResult({
    required String bookId,
    required String title,
    String? author,
    String? snippet,
    @Default(BookFormat.unknown) BookFormat format,
    String? coverPath,
    int? pageCount,
    @Default(0.0) double score,
  }) = _SearchResult;

  factory SearchResult.fromJson(Map<String, dynamic> json) =>
      _$SearchResultFromJson(json);
}