import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import '../core/database/database.dart';
import 'library_state.dart';

final _logger = Logger('ReaderNotifier');

@immutable
class ReaderState {
  final Book? currentBook;
  final int currentPage;
  final int totalPages;
  final double progress;
  final bool isLoading;
  final bool isMenuVisible;
  final String? error;

  const ReaderState({
    this.currentBook,
    this.currentPage = 0,
    this.totalPages = 0,
    this.progress = 0.0,
    this.isLoading = false,
    this.isMenuVisible = false,
    this.error,
  });

  ReaderState copyWith({
    Book? currentBook,
    int? currentPage,
    int? totalPages,
    double? progress,
    bool? isLoading,
    bool? isMenuVisible,
    String? error,
    bool clearError = false,
  }) {
    return ReaderState(
      currentBook: currentBook ?? this.currentBook,
      currentPage: currentPage ?? this.currentPage,
      totalPages: totalPages ?? this.totalPages,
      progress: progress ?? this.progress,
      isLoading: isLoading ?? this.isLoading,
      isMenuVisible: isMenuVisible ?? this.isMenuVisible,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class ReaderNotifier extends Notifier<ReaderState> {
  @override
  ReaderState build() {
    return const ReaderState();
  }

  Future<void> openBook(String bookId) async {
    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final db = await ref.read(dbProvider.future);
      final book = await db.getBookById(bookId);

      if (book != null) {
        state = state.copyWith(
          currentBook: book,
          currentPage: book.currentPage,
          totalPages: book.pageCount ?? 0,
          progress: book.readingProgress,
          isLoading: false,
        );
      } else {
        state = state.copyWith(
          isLoading: false,
          error: 'Book not found',
        );
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
      );
    }
  }

  void closeBook() {
    state = const ReaderState();
  }

  Future<void> goToPage(int page) async {
    if (page < 0 || page > state.totalPages) return;
    state = state.copyWith(currentPage: page);
    await _persistProgress();
  }

  Future<void> nextPage() async {
    if (state.currentPage < state.totalPages) {
      state = state.copyWith(currentPage: state.currentPage + 1);
      await _persistProgress();
    }
  }

  Future<void> previousPage() async {
    if (state.currentPage > 0) {
      state = state.copyWith(currentPage: state.currentPage - 1);
      await _persistProgress();
    }
  }

  void toggleMenu() {
    state = state.copyWith(isMenuVisible: !state.isMenuVisible);
  }

  void updateTotalPages(int totalPages) {
    state = state.copyWith(totalPages: totalPages);
  }

  void updateProgress(double progress) {
    state = state.copyWith(progress: progress);
  }

  Future<void> _persistProgress() async {
    final book = state.currentBook;
    if (book == null) return;

    final progress = state.totalPages > 0
        ? state.currentPage / state.totalPages
        : 0.0;

    state = state.copyWith(progress: progress);

    try {
      final db = await ref.read(dbProvider.future);
      await db.updateBookProgress(book.id, state.currentPage, progress);
    } catch (e, st) {
      _logger.warning('Failed to persist reading progress', e, st);
    }
  }
}

final readerProvider = NotifierProvider<ReaderNotifier, ReaderState>(
  ReaderNotifier.new,
);