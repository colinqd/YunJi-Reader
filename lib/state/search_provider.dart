import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/book.dart';
import '../models/search_result.dart';
import 'library_state.dart';

final bookSearchProvider =
    FutureProvider.family<List<SearchResult>, String>((ref, query) async {
  if (query.trim().isEmpty) {
    return [];
  }

  final service = await ref.watch(libraryServiceProvider.future);
  if (service == null) {
    return [];
  }
  final results = await service.search(query);

  return results
      .map((r) => SearchResult(
            bookId: r.bookId,
            title: r.title,
            author: r.author,
            snippet: r.snippet,
            format: _formatFromString(r.format),
            coverPath: r.coverPath,
            pageCount: r.pageCount,
            score: r.score,
          ))
      .toList();
});

BookFormat _formatFromString(String? value) {
  if (value == null) return BookFormat.unknown;
  for (final f in BookFormat.values) {
    if (f.name.toLowerCase() == value.toLowerCase()) {
      return f;
    }
  }
  return BookFormat.unknown;
}