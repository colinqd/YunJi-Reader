import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/book.dart';
import '../../state/library_state.dart';
import '../../state/settings_state.dart';
import 'book_card.dart';

class BookGrid extends ConsumerWidget {
  final List<BookUiModel> books;
  final bool isGridView;
  final VoidCallback? onBookTap;
  final BookshelfDensity density;
  final BookshelfGroupMode groupMode;
  final bool sortDescending;

  const BookGrid({
    super.key,
    required this.books,
    this.isGridView = true,
    this.onBookTap,
    this.density = BookshelfDensity.comfortable,
    this.groupMode = BookshelfGroupMode.none,
    this.sortDescending = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedBooks = ref.watch(selectedBooksProvider);
    final isSelecting = selectedBooks.isNotEmpty;

    if (books.isEmpty) {
      return const SizedBox.shrink();
    }

    if (!isGridView) {
      return _buildListView(context, ref, selectedBooks, isSelecting);
    }

    if (groupMode != BookshelfGroupMode.none) {
      return _buildGroupedGrid(context, ref, selectedBooks, isSelecting);
    }

    return _buildGridView(context, ref, selectedBooks, isSelecting);
  }

  // ============================================================
  // 响应式列数计算
  // ============================================================

  int _calculateColumns(double width, BuildContext context) {
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;

    switch (density) {
      case BookshelfDensity.compact:
        if (width < 360) return isLandscape ? 4 : 3;
        if (width < 600) return isLandscape ? 5 : 4;
        if (width < 840) return isLandscape ? 6 : 5;
        if (width < 1200) return isLandscape ? 7 : 6;
        return isLandscape ? 9 : 8;

      case BookshelfDensity.comfortable:
        if (width < 360) return isLandscape ? 3 : 2;
        if (width < 600) return isLandscape ? 4 : 3;
        if (width < 840) return isLandscape ? 5 : 4;
        if (width < 1200) return isLandscape ? 6 : 5;
        return isLandscape ? 7 : 6;

      case BookshelfDensity.coverOnly:
        if (width < 360) return isLandscape ? 3 : 2;
        if (width < 600) return isLandscape ? 4 : 3;
        if (width < 840) return isLandscape ? 5 : 4;
        if (width < 1200) return isLandscape ? 6 : 5;
        return isLandscape ? 7 : 6;

      case BookshelfDensity.adaptive:
        const minCardWidth = 110.0;
        const horizontalPadding = 32.0;
        const spacing = 10.0;
        final availableWidth = width - horizontalPadding;
        final rawColumns = ((availableWidth + spacing) / (minCardWidth + spacing)).floor();
        return rawColumns.clamp(isLandscape ? 4 : 2, isLandscape ? 12 : 8);
    }
  }

  double _childAspectRatio(int columns, double width) {
    switch (density) {
      case BookshelfDensity.compact:
        return 1 / 1.5;
      case BookshelfDensity.comfortable:
        return 2 / 3.5;
      case BookshelfDensity.coverOnly:
        return 2 / 3;
      case BookshelfDensity.adaptive:
        if (columns >= 7) return 1 / 1.35;
        if (columns >= 5) return 1 / 1.45;
        return 1 / 1.55;
    }
  }

  // ============================================================
  // 网格视图（可滚动）
  // ============================================================

  Widget _buildGridView(
    BuildContext context,
    WidgetRef ref,
    Set<String> selectedBooks,
    bool isSelecting,
  ) {
    final sortedBooks = _sortBooks(books);

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _calculateColumns(constraints.maxWidth, context);
        final aspectRatio = _childAspectRatio(columns, constraints.maxWidth);
        const spacing = 12.0;

        return _buildScrollableGrid(
          context,
          ref,
          sortedBooks,
          selectedBooks,
          isSelecting,
          columns,
          aspectRatio,
          spacing,
        );
      },
    );
  }

  // ============================================================
  // 分组网格
  // ============================================================

  Widget _buildGroupedGrid(
    BuildContext context,
    WidgetRef ref,
    Set<String> selectedBooks,
    bool isSelecting,
  ) {
    final groups = _groupBooks(books);
    final sortedGroups = Map.fromEntries(groups.entries);

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _calculateColumns(constraints.maxWidth, context);
        final aspectRatio = _childAspectRatio(columns, constraints.maxWidth);
        const spacing = 12.0;

        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 80),
          itemCount: sortedGroups.entries.length,
          itemBuilder: (context, index) {
            final entry = sortedGroups.entries.elementAt(index);
            final groupName = entry.key;
            final groupBooks = _sortBooks(entry.value);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    children: [
                      Text(
                        groupName,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${groupBooks.length}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
                        ),
                      ),
                    ],
                  ),
                ),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    childAspectRatio: aspectRatio,
                    crossAxisSpacing: spacing,
                    mainAxisSpacing: spacing,
                  ),
                  itemCount: groupBooks.length,
                  itemBuilder: (context, i) {
                    final book = groupBooks[i];
                    return _buildBookItem(context, ref, book, selectedBooks, isSelecting);
                  },
                ),
                const SizedBox(height: 8),
              ],
            );
          },
        );
      },
    );
  }

  // ============================================================
  // 列表视图（可滚动）
  // ============================================================

  Widget _buildListView(
    BuildContext context,
    WidgetRef ref,
    Set<String> selectedBooks,
    bool isSelecting,
  ) {
    final sortedBooks = _sortBooks(books);

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 80),
      itemCount: sortedBooks.length,
      itemBuilder: (context, index) {
        final book = sortedBooks[index];
        return _buildBookItem(context, ref, book, selectedBooks, isSelecting);
      },
    );
  }

  // ============================================================
  // 可滚动网格
  // ============================================================

  Widget _buildScrollableGrid(
    BuildContext context,
    WidgetRef ref,
    List<BookUiModel> books,
    Set<String> selectedBooks,
    bool isSelecting,
    int columns,
    double aspectRatio,
    double spacing,
  ) {
    final showScrollbar = books.length > 30;

    final grid = GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        childAspectRatio: aspectRatio,
        crossAxisSpacing: spacing,
        mainAxisSpacing: spacing,
      ),
      itemCount: books.length,
      itemBuilder: (context, index) {
        final book = books[index];
        return _buildBookItem(context, ref, book, selectedBooks, isSelecting);
      },
    );

    if (showScrollbar) {
      return Scrollbar(
        controller: PrimaryScrollController.of(context),
        child: grid,
      );
    }

    return grid;
  }

  // ============================================================
  // 单个书籍项
  // ============================================================

  Widget _buildBookItem(
    BuildContext context,
    WidgetRef ref,
    BookUiModel book,
    Set<String> selectedBooks,
    bool isSelecting,
  ) {
    return BookCard(
      book: book,
      isGridView: isGridView,
      isSelected: selectedBooks.contains(book.id),
      coverOnly: density == BookshelfDensity.coverOnly,
      onTap: () {
        if (isSelecting) {
          ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
        } else {
          context.go('/reader/${book.id}');
        }
      },
      onLongPress: () {
        // 长按进入选择模式，并选中该书
        ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
      },
    );
  }

  // ============================================================
  // 排序
  // ============================================================

  List<BookUiModel> _sortBooks(List<BookUiModel> books) {
    final sorted = List<BookUiModel>.from(books);
    sorted.sort((a, b) {
      int cmp = a.title.compareTo(b.title);
      return sortDescending ? -cmp : cmp;
    });
    return sorted;
  }

  // ============================================================
  // 分组
  // ============================================================

  Map<String, List<BookUiModel>> _groupBooks(List<BookUiModel> books) {
    switch (groupMode) {
      case BookshelfGroupMode.byFormat:
        final grouped = <String, List<BookUiModel>>{};
        for (final book in books) {
          final key = book.formatDisplayName;
          grouped.putIfAbsent(key, () => []).add(book);
        }
        final sortedKeys = grouped.keys.toList()..sort();
        return {for (final k in sortedKeys) k: grouped[k]!};

      case BookshelfGroupMode.byImportTime:
        final now = DateTime.now();
        final today = <BookUiModel>[];
        final thisWeek = <BookUiModel>[];
        final earlier = <BookUiModel>[];
        for (final book in books) {
          final diff = now.difference(book.addedAt);
          if (diff.inDays < 1) {
            today.add(book);
          } else if (diff.inDays < 7) {
            thisWeek.add(book);
          } else {
            earlier.add(book);
          }
        }
        final grouped = <String, List<BookUiModel>>{};
        if (today.isNotEmpty) grouped['今天'] = today;
        if (thisWeek.isNotEmpty) grouped['本周'] = thisWeek;
        if (earlier.isNotEmpty) grouped['更早'] = earlier;
        return grouped;

      case BookshelfGroupMode.none:
        return {'全部': books};
    }
  }
}