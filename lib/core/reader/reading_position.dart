/// Decodes the legacy one-based progress fraction used by PDF bookmarks.
/// A separately saved page takes precedence when opening without a bookmark.
int restoreFixedPage({
  required int pageCount,
  required double progress,
  int savedPage = 0,
}) {
  if (pageCount < 1) return 1;
  if (savedPage > 0) return savedPage.clamp(1, pageCount);
  return (progress * pageCount).round().clamp(1, pageCount);
}

/// Encodes the first paragraph shown on a text page without depending on the
/// current font size. The one-based ratio can also represent the end of a book.
double paragraphProgress(int index, int paragraphCount) {
  if (paragraphCount < 1) return 0;
  return (index + 1).clamp(1, paragraphCount) / paragraphCount;
}

int restoreParagraph(double progress, int paragraphCount) {
  if (paragraphCount < 1) return 0;
  return ((progress * paragraphCount).round() - 1).clamp(0, paragraphCount - 1);
}
