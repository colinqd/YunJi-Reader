import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/database.dart' show PlaylistsCompanion;
import '../../models/book.dart';
import '../../state/library_state.dart';
import '../../state/settings_state.dart';
import 'book_card.dart';

// ============================================================
// 书籍长按快捷菜单（供 BookGrid 与 BookshelfPage 共用）
// ============================================================

/// 弹出书籍快捷操作菜单
void showBookActionsDialog(
  BuildContext context,
  WidgetRef ref,
  BookUiModel book, {
  VoidCallback? onMove,
}) {
  final theme = Theme.of(context);
  final isFavorite = book.isFavorite;
  final hasProgress = book.readingProgress > 0;

  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder:
        (ctx) => SafeArea(
          // 操作项较多时在小屏上会超出弹层高度，允许滚动而不是布局溢出。
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 标题区：书名 + 作者
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        book.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: const Text('打开阅读'),
                  onTap: () {
                    Navigator.pop(ctx);
                    context.push('/reader/${book.id}');
                  },
                ),
                if (book.supportsPlaylist)
                  ListTile(
                    leading: const Icon(Icons.playlist_add),
                    title: const Text('添加到播放列表'),
                    onTap: () {
                      Navigator.pop(ctx);
                      showAddToPlaylistDialog(context, ref, book);
                    },
                  ),
                ListTile(
                  leading: Icon(
                    isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                    color: isFavorite ? Colors.amber : null,
                  ),
                  title: Text(isFavorite ? '取消收藏' : '加入收藏'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    try {
                      final db = await ref.read(dbProvider.future);
                      await db.toggleFavorite(book.id);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(isFavorite ? '已取消收藏' : '已加入收藏'),
                          ),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text('操作失败：$e')));
                      }
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('查看详情'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showBookDetailsDialog(context, book);
                  },
                ),
                if (hasProgress)
                  ListTile(
                    leading: const Icon(Icons.restart_alt),
                    title: const Text('重置阅读进度'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _confirmResetBookProgress(context, ref, book);
                    },
                  ),
                if (onMove != null)
                  ListTile(
                    leading: const Icon(Icons.drive_file_move),
                    title: const Text('移动到目录'),
                    onTap: () {
                      Navigator.pop(ctx);
                      onMove();
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.check_circle_outline),
                  title: const Text('选择该书'),
                  onTap: () {
                    Navigator.pop(ctx);
                    ref
                        .read(selectedBooksProvider.notifier)
                        .toggleSelection(book.id);
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.delete_outline,
                    color: theme.colorScheme.error,
                  ),
                  title: Text(
                    '删除书籍',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _confirmDeleteBook(context, ref, book);
                  },
                ),
              ],
            ),
          ),
        ),
  );
}

/// 添加到播放列表：选择已有列表或新建列表并添加
void showAddToPlaylistDialog(
  BuildContext context,
  WidgetRef ref,
  BookUiModel book,
) {
  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (sheetCtx) => SafeArea(
      child: Consumer(
        builder: (context, ref, _) {
          final playlists = ref.watch(playlistsProvider);
          return playlists.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
            error:
                (e, _) => Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('加载播放列表失败：$e'),
                ),
            data: (items) => ListView(
              shrinkWrap: true,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text(
                    '添加到播放列表',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (items.isEmpty)
                  const ListTile(
                    leading: Icon(Icons.queue_music, color: Colors.grey),
                    title: Text('还没有播放列表'),
                  ),
                for (final summary in items)
                  ListTile(
                    leading: const Icon(Icons.queue_music),
                    title: Text(
                      summary.playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text('${summary.itemCount} 项'),
                    onTap: () async {
                      Navigator.pop(sheetCtx);
                      try {
                        final db = await ref.read(dbProvider.future);
                        await db.addBookToPlaylist(
                          summary.playlist.id,
                          book.id,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('已添加到"${summary.playlist.name}"'),
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('添加失败：$e')),
                          );
                        }
                      }
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.add),
                  title: const Text('新建播放列表并添加'),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _createPlaylistAndAdd(context, ref, book);
                  },
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

Future<void> _createPlaylistAndAdd(
  BuildContext context,
  WidgetRef ref,
  BookUiModel book,
) async {
  final controller = TextEditingController();
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('新建播放列表'),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(
          hintText: '输入播放列表名称',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (value) => Navigator.of(ctx).pop(value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
          child: const Text('创建'),
        ),
      ],
    ),
  );
  if (name == null || name.isEmpty) return;
  try {
    final db = await ref.read(dbProvider.future);
    final playlist = await db.insertPlaylist(
      PlaylistsCompanion.insert(name: name),
    );
    await db.addBookToPlaylist(playlist.id, book.id);
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('已创建"$name"并添加')));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('创建失败：$e')));
    }
  }
}

/// 书籍详情对话框
void _showBookDetailsDialog(BuildContext context, BookUiModel book) {
  final theme = Theme.of(context);
  Widget row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            ),
          ),
        ),
        Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
      ],
    ),
  );

  showDialog(
    context: context,
    builder:
        (ctx) => AlertDialog(
          title: Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                row('作者', book.author),
                row('格式', book.formatDisplayName),
                row('文件大小', book.fileSizeDisplay),
                if (book.pageCount != null && book.pageCount! > 0)
                  row('页数', '${book.pageCount} 页'),
                row('阅读进度', '${(book.readingProgress * 100).toInt()}%'),
                row('阅读次数', '${book.readCount} 次'),
                row('添加时间', _formatDateTime(book.addedAt)),
                if (book.lastReadAt != null)
                  row('最近阅读', _formatDateTime(book.lastReadAt!)),
                if (book.publisher != null && book.publisher!.isNotEmpty)
                  row('出版社', book.publisher!),
                if (book.language.isNotEmpty) row('语言', book.language),
                row('文件路径', book.filePath),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('关闭'),
            ),
          ],
        ),
  );
}

String _formatDateTime(DateTime dt) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
}

void _confirmResetBookProgress(
  BuildContext context,
  WidgetRef ref,
  BookUiModel book,
) {
  showDialog(
    context: context,
    builder:
        (ctx) => AlertDialog(
          title: const Text('重置阅读进度'),
          content: Text('确定要将《${book.title}》的阅读进度重置为 0 吗？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  final db = await ref.read(dbProvider.future);
                  await db.updateBookProgress(book.id, 0, 0.0);
                  if (context.mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(const SnackBar(content: Text('已重置阅读进度')));
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text('重置失败：$e')));
                  }
                }
              },
              child: const Text('重置'),
            ),
          ],
        ),
  );
}

void _confirmDeleteBook(BuildContext context, WidgetRef ref, BookUiModel book) {
  final theme = Theme.of(context);
  showDialog(
    context: context,
    builder:
        (ctx) => AlertDialog(
          title: const Text('删除书籍'),
          content: Text('确定要删除《${book.title}》吗？\n此操作将同时删除其书签、高亮和标签，且不可恢复。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  final db = await ref.read(dbProvider.future);
                  await db.deleteBook(book.id);
                  ref
                      .read(selectedBooksProvider.notifier)
                      .removeFromSelection(book.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('已删除《${book.title}》')),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text('删除失败：$e')));
                  }
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
              ),
              child: const Text('删除'),
            ),
          ],
        ),
  );
}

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
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    switch (density) {
      case BookshelfDensity.compact:
        if (width < 360) return isLandscape ? 5 : 4;
        if (width < 600) return isLandscape ? 6 : 5;
        if (width < 840) return isLandscape ? 7 : 6;
        if (width < 1200) return isLandscape ? 8 : 7;
        return isLandscape ? 10 : 9;

      case BookshelfDensity.comfortable:
        if (width < 360) return isLandscape ? 4 : 3;
        if (width < 600) return isLandscape ? 5 : 4;
        if (width < 840) return isLandscape ? 6 : 5;
        if (width < 1200) return isLandscape ? 7 : 6;
        return isLandscape ? 8 : 7;

      case BookshelfDensity.coverOnly:
        if (width < 360) return isLandscape ? 4 : 3;
        if (width < 600) return isLandscape ? 5 : 4;
        if (width < 840) return isLandscape ? 6 : 5;
        if (width < 1200) return isLandscape ? 7 : 6;
        return isLandscape ? 8 : 7;

      case BookshelfDensity.adaptive:
        const minCardWidth = 90.0;
        const horizontalPadding = 32.0;
        const spacing = 8.0;
        final availableWidth = width - horizontalPadding;
        final rawColumns =
            ((availableWidth + spacing) / (minCardWidth + spacing)).floor();
        return rawColumns.clamp(isLandscape ? 5 : 3, isLandscape ? 12 : 9);
    }
  }

  double _childAspectRatio(int columns, double width) {
    switch (density) {
      case BookshelfDensity.compact:
        return 1 / 1.55;
      case BookshelfDensity.comfortable:
        return 2 / 3.4;
      case BookshelfDensity.coverOnly:
        return 2 / 3;
      case BookshelfDensity.adaptive:
        if (columns >= 7) return 1 / 1.4;
        if (columns >= 5) return 1 / 1.5;
        return 1 / 1.6;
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
    final groups = groupBooks(books, groupMode);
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
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.4),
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
                    return _buildBookItem(
                      context,
                      ref,
                      book,
                      selectedBooks,
                      isSelecting,
                    );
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

    final showScrollbar = books.length > 30;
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
          context.push('/reader/${book.id}');
        }
      },
      onLongPress: () {
        ref.read(selectedDirectoriesProvider.notifier).state = {};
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
}

Map<String, List<BookUiModel>> groupBooks(
  List<BookUiModel> books,
  BookshelfGroupMode groupMode,
) {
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

    case BookshelfGroupMode.byAuthor:
      final grouped = <String, List<BookUiModel>>{};
      for (final book in books) {
        final key = book.author.isEmpty ? '未知作者' : book.author;
        grouped.putIfAbsent(key, () => []).add(book);
      }
      final sortedKeys = grouped.keys.toList()..sort();
      return {for (final k in sortedKeys) k: grouped[k]!};

    case BookshelfGroupMode.byFavorite:
      final fav = <BookUiModel>[];
      final normal = <BookUiModel>[];
      for (final book in books) {
        if (book.isFavorite) {
          fav.add(book);
        } else {
          normal.add(book);
        }
      }
      final grouped = <String, List<BookUiModel>>{};
      if (fav.isNotEmpty) grouped['收藏'] = fav;
      if (normal.isNotEmpty) grouped['普通'] = normal;
      return grouped;

    case BookshelfGroupMode.none:
      return {'全部': books};
  }
}
