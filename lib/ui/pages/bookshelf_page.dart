import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/database.dart'
    show Directory, DirectoriesCompanion, ImportBatch;
import '../../core/library/book_deletion.dart';
import '../../core/update/update_service.dart';
import '../../models/book.dart';
import '../../state/library_state.dart';
import '../../state/settings_state.dart';
import '../widgets/book_card.dart';
import '../widgets/book_grid.dart';
import '../widgets/bookshelf_settings.dart';
import '../widgets/delete_confirm_dialog.dart';
import '../widgets/import_dialog.dart';
import '../widgets/update_prompt.dart';

/// 按格式和阅读状态筛选书籍
List<BookUiModel> _filterBooks(
  List<BookUiModel> books,
  BookFormat? format,
  ReadingStatusFilter status,
) {
  if (format == null && status == ReadingStatusFilter.all) return books;
  return books.where((b) {
    if (format != null && b.format != format) return false;
    switch (status) {
      case ReadingStatusFilter.all:
        break;
      case ReadingStatusFilter.unread:
        if (b.readingProgress > 0) return false;
        break;
      case ReadingStatusFilter.reading:
        if (b.readingProgress == 0 || b.readingProgress >= 1) return false;
        break;
      case ReadingStatusFilter.finished:
        if (b.readingProgress < 1) return false;
        break;
    }
    return true;
  }).toList();
}

final _shelfBooksProvider = Provider.autoDispose.family<
  AsyncValue<
    ({
      List<BookUiModel> books,
      Map<String, List<BookUiModel>>? groups,
      bool hasBooks,
    })
  >,
  String?
>((ref, directoryId) {
  final books =
      directoryId == null
          ? ref.watch(unclassifiedBooksProvider)
          : ref.watch(directoryBooksProvider(directoryId));
  final sortDescending = ref.watch(bookshelfSortOrderProvider);
  final sortField = ref.watch(bookshelfSortFieldProvider);
  final groupMode = ref.watch(bookshelfGroupProvider);
  final format = ref.watch(bookshelfFilterFormatProvider);
  final status = ref.watch(bookshelfFilterReadingStatusProvider);
  return books.whenData((items) {
    final sorted = _sortBooks(
      _filterBooks(items, format, status),
      sortDescending,
      sortField,
    );
    return (
      books: sorted,
      groups:
          groupMode == BookshelfGroupMode.none
              ? null
              : groupBooks(sorted, groupMode),
      hasBooks: items.isNotEmpty,
    );
  });
});

List<BookUiModel> _sortBooks(
  List<BookUiModel> books,
  bool sortDesc,
  BookshelfSortField field,
) {
  final sorted = List<BookUiModel>.from(books);
  int compare(BookUiModel a, BookUiModel b) {
    int cmp;
    switch (field) {
      case BookshelfSortField.author:
        cmp = a.author.compareTo(b.author);
        break;
      case BookshelfSortField.addedAt:
        cmp = a.addedAt.compareTo(b.addedAt);
        break;
      case BookshelfSortField.fileSize:
        cmp = a.fileSize.compareTo(b.fileSize);
        break;
      case BookshelfSortField.title:
        cmp = a.title.compareTo(b.title);
        break;
    }
    return sortDesc ? -cmp : cmp;
  }

  sorted.sort(compare);
  return sorted;
}

class BookshelfPage extends ConsumerWidget {
  const BookshelfPage({super.key});

  /// 自动检查更新每次进程只调度一次。
  static bool _autoUpdateScheduled = false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedBooks = ref.watch(selectedBooksProvider);
    final isSelecting = selectedBooks.isNotEmpty;
    final selectedDirs = ref.watch(selectedDirectoriesProvider);
    final isDirSelecting = selectedDirs.isNotEmpty;
    final isGrid = ref.watch(pageLayoutModeProvider);
    final browsingDirId = ref.watch(browsingDirectoryProvider);
    _scheduleUpdateCheck(context);

    return Scaffold(
      appBar:
          isSelecting
              ? _buildSelectionAppBar(context, ref, selectedBooks, isGrid)
              : isDirSelecting
              ? _buildDirectorySelectionAppBar(context, ref, selectedDirs)
              : _buildMainAppBar(context, ref, isGrid),
      body: _buildDirectoryView(context, ref, isGrid, browsingDirId),
      floatingActionButton:
          (isSelecting || isDirSelecting)
              ? null
              : FloatingActionButton(
                onPressed: () => _showImportDialog(context, browsingDirId),
                child: const Icon(Icons.add),
              ),
    );
  }

  /// 启动后静默检查更新（每日最多一次），发现新版本时弹窗提示。
  void _scheduleUpdateCheck(BuildContext context) {
    if (_autoUpdateScheduled) return;
    _autoUpdateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!context.mounted) return;
      if (!await UpdateService.autoCheckDue()) return;
      if (!context.mounted) return;
      await checkForUpdates(context, silent: true);
    });
  }

  // ============================================================
  // 统一目录浏览视图（文件管理器风格）
  // ============================================================

  /// 统一的目录浏览视图（文件管理器风格）
  /// - browsingDirId == null: 根目录级别，显示根目录列表 + 未分类书籍
  /// - browsingDirId != null: 子目录级别，显示子目录列表 + 该目录下的书籍
  Widget _buildDirectoryView(
    BuildContext context,
    WidgetRef ref,
    bool isGrid,
    String? browsingDirId,
  ) {
    final theme = Theme.of(context);
    final density = ref.watch(bookshelfDensityProvider);

    // 获取当前目录信息（用于面包屑导航）
    final currentDirAsync =
        browsingDirId != null
            ? ref.watch(directoryByIdProvider(browsingDirId))
            : null;

    // 获取子目录列表
    final dirsAsync =
        browsingDirId != null
            ? ref.watch(childDirectoriesProvider(browsingDirId))
            : ref.watch(rootDirectoriesProvider);

    final booksAsync = ref.watch(_shelfBooksProvider(browsingDirId));
    final selectedBooks = ref.watch(selectedBooksProvider);
    final selectedDirs = ref.watch(selectedDirectoriesProvider);
    final isSelecting = selectedBooks.isNotEmpty;
    final isDirSelecting = selectedDirs.isNotEmpty;

    return CustomScrollView(
      slivers: [
        // 面包屑导航（浏览子目录时显示）
        if (browsingDirId != null)
          SliverToBoxAdapter(
            child: _buildBreadcrumb(context, ref, currentDirAsync),
          ),

        // 子目录列表
        dirsAsync.when(
          loading: () => const SliverToBoxAdapter(child: SizedBox.shrink()),
          error:
              (e, _) =>
                  SliverToBoxAdapter(child: Center(child: Text('加载目录失败: $e'))),
          data: (directories) {
            if (directories.isEmpty) {
              return const SliverToBoxAdapter(child: SizedBox.shrink());
            }
            return SlidableAutoCloseBehavior(
              child: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final dir = directories[index];
                  final card = _DirectoryCard(
                    directory: dir,
                    isBrowsing: false,
                    isSelected: selectedDirs.contains(dir.id),
                    childCount: 0,
                    bookCount: 0,
                    onTap: () {
                      if (isDirSelecting) {
                        _toggleDirectorySelection(ref, dir.id);
                        return;
                      }
                      ref.read(selectedBooksProvider.notifier).clearSelection();
                      ref.read(selectedDirectoriesProvider.notifier).state = {};
                      ref.read(browsingDirectoryProvider.notifier).state =
                          dir.id;
                    },
                    onLongPress: () => _toggleDirectorySelection(ref, dir.id),
                  );
                  if (isSelecting || isDirSelecting) return card;
                  return Slidable(
                    key: ValueKey(dir.id),
                    endActionPane: ActionPane(
                      motion: const ScrollMotion(),
                      extentRatio: 0.28,
                      children: [
                        SlidableAction(
                          onPressed: (_) =>
                              _confirmDeleteDirectory(context, ref, dir),
                          backgroundColor:
                              Theme.of(context).colorScheme.error,
                          foregroundColor:
                              Theme.of(context).colorScheme.onError,
                          icon: Icons.delete_outline,
                          label: '删除',
                        ),
                      ],
                    ),
                    child: card,
                  );
                }, childCount: directories.length),
              ),
            );
          },
        ),

        // 书籍区域
        ...booksAsync.when<List<Widget>>(
          loading:
              () => const [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
              ],
          error:
              (e, _) => [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(child: Text('加载书籍失败: $e')),
                  ),
                ),
              ],
          data: (view) {
            if (view.books.isEmpty) {
              return [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(
                      child: Text(
                        view.hasBooks
                            ? '没有符合筛选条件的书籍'
                            : browsingDirId == null
                            ? '暂无未归档书籍'
                            : '此目录暂无书籍',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ];
            }

            Widget buildBooks(List<BookUiModel> books) {
              if (!isGrid) {
                return SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _BookTile(
                      key: ValueKey(books[index].id),
                      book: books[index],
                      isGrid: false,
                      onTap: () => context.push('/reader/${books[index].id}'),
                      onMove:
                          () => _showMoveDialog(context, {
                            books[index].id,
                          }, browsingDirId),
                      onDelete:
                          () => _confirmDeleteBook(
                            context,
                            ref,
                            books[index],
                          ),
                    ),
                    childCount: books.length,
                  ),
                );
              }
              final columns = _calcColumns(
                MediaQuery.sizeOf(context).width,
                density,
              );
              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    childAspectRatio: _calcAspect(density, columns),
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final book = books[index];
                    return BookCard(
                      key: ValueKey(book.id),
                      book: book,
                      isGridView: true,
                      coverOnly: density == BookshelfDensity.coverOnly,
                      isSelected: selectedBooks.contains(book.id),
                      onTap: () {
                        if (selectedBooks.isNotEmpty) {
                          ref
                              .read(selectedBooksProvider.notifier)
                              .toggleSelection(book.id);
                        } else {
                          context.push('/reader/${book.id}');
                        }
                      },
                      onLongPress: () {
                        ref
                            .read(selectedDirectoriesProvider.notifier)
                            .state = {};
                        ref
                            .read(selectedBooksProvider.notifier)
                            .toggleSelection(book.id);
                      },
                    );
                  }, childCount: books.length),
                ),
              );
            }

            final groups = view.groups;
            return [
              if (groups == null)
                buildBooks(view.books)
              else
                for (final group in groups.entries) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Text(
                        '${group.key} · ${group.value.length}',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ),
                  buildBooks(group.value),
                ],
              const SliverPadding(padding: EdgeInsets.only(bottom: 80)),
            ];
          },
        ),
      ],
    );
  }

  /// 面包屑导航（浏览子目录时显示）
  Widget _buildBreadcrumb(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<Directory?>? currentDirAsync,
  ) {
    final theme = Theme.of(context);
    final dirName = currentDirAsync?.valueOrNull?.name ?? '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              // 返回上级目录
              final parent = currentDirAsync?.valueOrNull?.parentId;
              ref.read(selectedBooksProvider.notifier).clearSelection();
              ref.read(browsingDirectoryProvider.notifier).state = parent;
            },
          ),
          Expanded(
            child: Text(
              dirName,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  /// 网格列数计算
  int _calcColumns(double width, BookshelfDensity density) {
    switch (density) {
      case BookshelfDensity.compact:
        if (width < 360) return 4;
        if (width < 600) return 6;
        return 8;
      case BookshelfDensity.comfortable:
        if (width < 360) return 3;
        if (width < 600) return 4;
        return 6;
      case BookshelfDensity.coverOnly:
        if (width < 360) return 3;
        if (width < 600) return 4;
        return 5;
      case BookshelfDensity.adaptive:
        if (width < 360) return 3;
        if (width < 600) return 5;
        return 6;
    }
  }

  /// 网格宽高比计算
  double _calcAspect(BookshelfDensity density, int columns) {
    switch (density) {
      case BookshelfDensity.compact:
        return columns >= 6 ? 0.5 : 0.62;
      case BookshelfDensity.comfortable:
        return columns >= 5 ? 0.55 : 0.65;
      case BookshelfDensity.coverOnly:
        return columns >= 4 ? 0.58 : 0.68;
      case BookshelfDensity.adaptive:
        return columns >= 5 ? 0.55 : 0.65;
    }
  }

  Future<void> _confirmDeleteSelected(
    BuildContext context,
    WidgetRef ref,
    Set<String> selectedBooks,
  ) async {
    final allBooks = ref.read(allBooksProvider).valueOrNull ?? [];
    final books =
        allBooks.where((book) => selectedBooks.contains(book.id)).toList();
    if (books.isEmpty) return;
    final result = await showDeleteConfirmDialog(
      context,
      title: '删除书籍',
      message: '确定要删除选中的 ${books.length} 本书籍吗？\n将同时从书库和所有播放列表移除。',
      allowDeleteFiles: true,
    );
    if (result == null) return;
    try {
      final db = await ref.read(dbProvider.future);
      final deleted = await deleteBooksPermanently(
        db,
        books,
        deleteLocalFiles: result.deleteLocalFiles,
      );
      ref.read(selectedBooksProvider.notifier).clearSelection();
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(deleted.summary)));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('删除失败：$e')));
    }
  }

  /// 删除单本书籍（列表左滑与快捷操作共用）。
  Future<void> _confirmDeleteBook(
    BuildContext context,
    WidgetRef ref,
    BookUiModel book,
  ) async {
    final result = await showDeleteConfirmDialog(
      context,
      title: '删除书籍',
      message: '确定要删除「${book.title}」吗？\n将同时从书库和所有播放列表移除。',
      allowDeleteFiles: true,
    );
    if (result == null) return;
    try {
      final db = await ref.read(dbProvider.future);
      final deleted = await deleteBooksPermanently(
        db,
        [book],
        deleteLocalFiles: result.deleteLocalFiles,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(deleted.summary)));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('删除失败：$e')));
    }
  }

  // ============================================================
  // AppBar
  // ============================================================

  PreferredSizeWidget _buildMainAppBar(
    BuildContext context,
    WidgetRef ref,
    bool isGrid,
  ) {
    // 布局模式切换已整合到书架设置面板，顶栏保留设置入口与工具菜单
    return AppBar(
      title: const Text('书架'),
      actions: [
        IconButton(
          icon: const Icon(Icons.queue_music),
          tooltip: '播放列表',
          onPressed: () => context.push('/playlists'),
        ),
        IconButton(
          icon: const Icon(Icons.tune),
          onPressed:
              () => showModalBottomSheet(
                context: context,
                builder: (_) => const BookshelfSettingsSheet(),
              ),
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert),
          onSelected: (value) {
            switch (value) {
              case 'newDir':
                _showCreateRootDirDialog(context, ref);
                break;
              case 'duplicates':
                showDialog(
                  context: context,
                  builder: (_) => const _DuplicateFilesDialog(),
                );
                break;
              case 'importHistory':
                showDialog(
                  context: context,
                  builder: (_) => const _ImportHistoryDialog(),
                );
                break;
              case 'storageStats':
                showDialog(
                  context: context,
                  builder: (_) => const _StorageStatsDialog(),
                );
                break;
            }
          },
          itemBuilder:
              (context) => const [
                PopupMenuItem(
                  value: 'newDir',
                  child: ListTile(
                    leading: Icon(Icons.create_new_folder),
                    title: Text('新建目录'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'duplicates',
                  child: ListTile(
                    leading: Icon(Icons.content_copy),
                    title: Text('重复文件检测'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'importHistory',
                  child: ListTile(
                    leading: Icon(Icons.history),
                    title: Text('导入历史'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'storageStats',
                  child: ListTile(
                    leading: Icon(Icons.storage),
                    title: Text('存储统计'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
        ),
      ],
    );
  }

  PreferredSizeWidget _buildSelectionAppBar(
    BuildContext context,
    WidgetRef ref,
    Set<String> selectedBooks,
    bool isGrid,
  ) {
    // 解析选中的书籍（用于重命名、判断收藏状态）
    final allBooks = ref.watch(allBooksProvider).valueOrNull ?? [];
    final selectedBookModels =
        allBooks.where((b) => selectedBooks.contains(b.id)).toList();
    final allFavorited =
        selectedBookModels.isNotEmpty &&
        selectedBookModels.every((b) => b.isFavorite);

    final browsingDirId = ref.read(browsingDirectoryProvider);
    final visibleBooks =
        ref.watch(_shelfBooksProvider(browsingDirId)).valueOrNull?.books ??
        const <BookUiModel>[];
    final allSelected =
        visibleBooks.isNotEmpty &&
        visibleBooks.every((book) => selectedBooks.contains(book.id));

    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.close),
        onPressed:
            () => ref.read(selectedBooksProvider.notifier).clearSelection(),
      ),
      title: Text('已选择 ${selectedBooks.length} 本'),
      actions: [
        IconButton(
          icon: Icon(allSelected ? Icons.deselect : Icons.select_all),
          tooltip: allSelected ? '取消全选' : '全选',
          onPressed: () {
            if (allSelected) {
              ref.read(selectedBooksProvider.notifier).clearSelection();
            } else {
              ref
                  .read(selectedBooksProvider.notifier)
                  .selectAll(visibleBooks.map((book) => book.id).toList());
            }
          },
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert),
          onSelected: (value) {
            switch (value) {
              case 'rename':
                if (selectedBookModels.length == 1) {
                  _showRenameBookDialog(context, ref, selectedBookModels.first);
                }
                break;
              case 'addToPlaylist':
                if (selectedBookModels.length == 1) {
                  showAddToPlaylistDialog(
                    context,
                    ref,
                    selectedBookModels.first,
                  );
                }
                break;
              case 'move':
                _showMoveDialog(
                  context,
                  selectedBooks,
                  ref.read(browsingDirectoryProvider),
                );
                break;
              case 'favorite':
                _batchSetFavorite(context, ref, selectedBooks, !allFavorited);
                break;
              case 'resetProgress':
                _batchResetProgress(context, ref, selectedBooks);
                break;
            }
          },
          itemBuilder:
              (context) => [
                if (selectedBookModels.length == 1)
                  const PopupMenuItem(
                    value: 'rename',
                    child: ListTile(
                      leading: Icon(Icons.edit),
                      title: Text('重命名'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                if (selectedBookModels.length == 1 &&
                    selectedBookModels.first.supportsPlaylist)
                  const PopupMenuItem(
                    value: 'addToPlaylist',
                    child: ListTile(
                      leading: Icon(Icons.playlist_add),
                      title: Text('添加到播放列表'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                const PopupMenuItem(
                  value: 'move',
                  child: ListTile(
                    leading: Icon(Icons.drive_file_move),
                    title: Text('移动到目录'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'favorite',
                  child: ListTile(
                    leading: Icon(
                      allFavorited ? Icons.star : Icons.star_border,
                    ),
                    title: Text(allFavorited ? '取消收藏' : '加入收藏'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem(
                  value: 'resetProgress',
                  child: ListTile(
                    leading: Icon(Icons.restart_alt),
                    title: Text('重置阅读进度'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _confirmDeleteSelected(context, ref, selectedBooks),
        ),
      ],
    );
  }

  void _showImportDialog(BuildContext context, String? targetDirId) {
    showDialog(
      context: context,
      builder: (_) => ImportDialog(targetDirectoryId: targetDirId),
    );
  }

  // ============================================================
  // 书籍重命名/移动
  // ============================================================

  void _showRenameBookDialog(
    BuildContext context,
    WidgetRef ref,
    BookUiModel book,
  ) {
    final controller = TextEditingController(text: book.title);
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('重命名书籍'),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '输入新书名',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (value) async {
                final newTitle = controller.text.trim();
                if (newTitle.isEmpty || newTitle == book.title) {
                  Navigator.of(ctx).pop();
                  return;
                }
                try {
                  final db = await ref.read(dbProvider.future);
                  await db.updateBookMetadata(book.id, title: newTitle);
                  if (ctx.mounted) {
                    Navigator.of(ctx).pop();
                    ScaffoldMessenger.of(
                      ctx,
                    ).showSnackBar(SnackBar(content: Text('已重命名为"$newTitle"')));
                  }
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(
                      ctx,
                    ).showSnackBar(SnackBar(content: Text('重命名失败：$e')));
                  }
                }
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () async {
                  final newTitle = controller.text.trim();
                  if (newTitle.isEmpty || newTitle == book.title) {
                    Navigator.of(ctx).pop();
                    return;
                  }
                  try {
                    final db = await ref.read(dbProvider.future);
                    await db.updateBookMetadata(book.id, title: newTitle);
                    if (ctx.mounted) {
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text('已重命名为"$newTitle"')),
                      );
                    }
                  } catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(
                        ctx,
                      ).showSnackBar(SnackBar(content: Text('重命名失败：$e')));
                    }
                  }
                },
                child: const Text('保存'),
              ),
            ],
          ),
    );
  }

  void _showMoveDialog(
    BuildContext context,
    Set<String> bookIds,
    String? sourceDirectoryId,
  ) {
    showDialog<void>(
      context: context,
      builder:
          (_) => _MoveBooksDialog(
            bookIds: bookIds,
            sourceDirectoryId: sourceDirectoryId,
          ),
    );
  }

  /// 批量设置收藏状态
  void _batchSetFavorite(
    BuildContext context,
    WidgetRef ref,
    Set<String> bookIds,
    bool value,
  ) async {
    try {
      final db = await ref.read(dbProvider.future);
      for (final id in bookIds) {
        await db.setFavorite(id, value);
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              value ? '已收藏 ${bookIds.length} 本' : '已取消收藏 ${bookIds.length} 本',
            ),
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
  }

  /// 批量重置阅读进度（带确认）
  void _batchResetProgress(
    BuildContext context,
    WidgetRef ref,
    Set<String> bookIds,
  ) {
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('重置阅读进度'),
            content: Text('确定要重置选中的 ${bookIds.length} 本书的阅读进度吗？'),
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
                    for (final id in bookIds) {
                      await db.updateBookProgress(id, 0, 0.0);
                    }
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('已重置 ${bookIds.length} 本书的进度')),
                      );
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

  // ============================================================
  // 子目录操作
  // ============================================================

  void _toggleDirectorySelection(WidgetRef ref, String id) {
    if (ref.read(selectedBooksProvider).isNotEmpty) {
      ref.read(selectedBooksProvider.notifier).clearSelection();
    }
    final notifier = ref.read(selectedDirectoriesProvider.notifier);
    final current = ref.read(selectedDirectoriesProvider);
    notifier.state =
        current.contains(id)
            ? ({...current}..remove(id))
            : {...current, id};
  }

  PreferredSizeWidget _buildDirectorySelectionAppBar(
    BuildContext context,
    WidgetRef ref,
    Set<String> selectedDirs,
  ) {
    final browsingDirId = ref.watch(browsingDirectoryProvider);
    final dirsAsync =
        browsingDirId != null
            ? ref.watch(childDirectoriesProvider(browsingDirId))
            : ref.watch(rootDirectoriesProvider);
    final dirs = dirsAsync.valueOrNull ?? const <Directory>[];
    final ids = dirs.map((dir) => dir.id).toSet();
    final selectedCount = selectedDirs.intersection(ids).length;
    final allSelected = ids.isNotEmpty && selectedCount == ids.length;
    final selectedDirList =
        dirs.where((dir) => selectedDirs.contains(dir.id)).toList();
    final singleDir = selectedDirList.length == 1 ? selectedDirList.first : null;

    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: '退出多选',
        onPressed: () =>
            ref.read(selectedDirectoriesProvider.notifier).state = {},
      ),
      title: Text('已选择 $selectedCount 个目录'),
      actions: [
        IconButton(
          icon: Icon(allSelected ? Icons.deselect : Icons.select_all),
          tooltip: allSelected ? '取消全选' : '全选',
          onPressed: () {
            ref.read(selectedDirectoriesProvider.notifier).state =
                allSelected ? {} : ids;
          },
        ),
        if (singleDir != null)
          PopupMenuButton<String>(
            onSelected: (value) {
              final dir = singleDir;
              ref.read(selectedDirectoriesProvider.notifier).state = {};
              switch (value) {
                case 'open':
                  ref.read(selectedBooksProvider.notifier).clearSelection();
                  ref.read(browsingDirectoryProvider.notifier).state = dir.id;
                  break;
                case 'rename':
                  _showRenameSubDirDialog(context, ref, dir);
                  break;
                case 'newChild':
                  _showCreateChildDialog(context, ref, dir);
                  break;
              }
            },
            itemBuilder:
                (context) => const [
                  PopupMenuItem(
                    value: 'open',
                    child: ListTile(
                      leading: Icon(Icons.folder_open),
                      title: Text('打开该目录'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'rename',
                    child: ListTile(
                      leading: Icon(Icons.edit),
                      title: Text('重命名'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'newChild',
                    child: ListTile(
                      leading: Icon(Icons.create_new_folder_outlined),
                      title: Text('新建子目录'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ],
          ),
        IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: '删除选中的目录',
          onPressed:
              selectedCount == 0
                  ? null
                  : () => _confirmDeleteSelectedDirectories(
                    context,
                    ref,
                    selectedDirList,
                  ),
        ),
      ],
    );
  }

  Future<void> _confirmDeleteSelectedDirectories(
    BuildContext context,
    WidgetRef ref,
    List<Directory> dirs,
  ) async {
    if (dirs.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('删除目录'),
            content: Text(
              '确定要删除选中的 ${dirs.length} 个目录吗？\n'
              '目录下的书籍不会被删除，只会清除目录关联。',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                ),
                child: const Text('删除'),
              ),
            ],
          ),
    );
    if (confirmed != true) return;
    try {
      final db = await ref.read(dbProvider.future);
      for (final dir in dirs) {
        await db.deleteDirectoryWithContents(dir.id);
      }
      ref.read(selectedDirectoriesProvider.notifier).state = {};
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('已删除 ${dirs.length} 个目录')));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('删除失败：$e')));
    }
  }

  void _confirmDeleteDirectory(
    BuildContext context,
    WidgetRef ref,
    Directory dir,
  ) {
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('删除目录'),
            content: Text(
              '确定要删除目录"${dir.name}"吗？\n\n'
              '该目录下的所有子目录和书籍关联都会被清除，书籍文件不会被删除。',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () async {
                  try {
                    final db = await ref.read(dbProvider.future);
                    await db.deleteDirectoryWithContents(dir.id);
                    if (ref.read(browsingDirectoryProvider) == dir.id) {
                      ref.read(browsingDirectoryProvider.notifier).state = null;
                    }
                    if (ctx.mounted) {
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text('已删除目录"${dir.name}"')),
                      );
                    }
                  } catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(
                        ctx,
                      ).showSnackBar(SnackBar(content: Text('删除失败：$e')));
                    }
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                ),
                child: const Text('删除'),
              ),
            ],
          ),
    );
  }

  void _showCreateRootDirDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('新建目录'),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '输入目录名称',
                border: OutlineInputBorder(),
              ),
              onSubmitted:
                  (value) => _performCreateRootDir(ctx, ref, controller),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => _performCreateRootDir(ctx, ref, controller),
                child: const Text('创建'),
              ),
            ],
          ),
    );
  }

  Future<void> _performCreateRootDir(
    BuildContext ctx,
    WidgetRef ref,
    TextEditingController controller,
  ) async {
    final name = controller.text.trim();
    if (name.isEmpty) return;
    try {
      final db = await ref.read(dbProvider.future);
      await db.insertDirectory(DirectoriesCompanion.insert(name: name));
      if (ctx.mounted) {
        Navigator.of(ctx).pop();
        ScaffoldMessenger.of(
          ctx,
        ).showSnackBar(SnackBar(content: Text('已创建目录"$name"')));
      }
    } catch (e) {
      if (ctx.mounted) {
        ScaffoldMessenger.of(
          ctx,
        ).showSnackBar(SnackBar(content: Text('创建失败：$e')));
      }
    }
  }

  void _showCreateChildDialog(
    BuildContext context,
    WidgetRef ref,
    Directory parent,
  ) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text('在"${parent.name}"下新建子目录'),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '输入子目录名称',
                border: OutlineInputBorder(),
              ),
              onSubmitted:
                  (value) =>
                      _performCreateChildDir(ctx, ref, parent, controller),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed:
                    () => _performCreateChildDir(ctx, ref, parent, controller),
                child: const Text('创建'),
              ),
            ],
          ),
    );
  }

  Future<void> _performCreateChildDir(
    BuildContext ctx,
    WidgetRef ref,
    Directory parent,
    TextEditingController controller,
  ) async {
    final name = controller.text.trim();
    if (name.isEmpty) return;
    try {
      final db = await ref.read(dbProvider.future);
      await db.insertDirectory(
        DirectoriesCompanion.insert(name: name, parentId: Value(parent.id)),
      );
      if (ctx.mounted) {
        Navigator.of(ctx).pop();
        ScaffoldMessenger.of(
          ctx,
        ).showSnackBar(SnackBar(content: Text('已创建子目录"$name"')));
      }
    } catch (e) {
      if (ctx.mounted) {
        ScaffoldMessenger.of(
          ctx,
        ).showSnackBar(SnackBar(content: Text('创建失败：$e')));
      }
    }
  }

  void _showRenameSubDirDialog(
    BuildContext context,
    WidgetRef ref,
    Directory dir,
  ) {
    final controller = TextEditingController(text: dir.name);
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('重命名子目录'),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '输入新名称',
                border: OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () async {
                  final newName = controller.text.trim();
                  if (newName.isEmpty || newName == dir.name) {
                    Navigator.of(ctx).pop();
                    return;
                  }
                  try {
                    final db = await ref.read(dbProvider.future);
                    await db.updateDirectoryName(dir.id, newName);
                    if (ctx.mounted) {
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text('已重命名为"$newName"')),
                      );
                    }
                  } catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(
                        ctx,
                      ).showSnackBar(SnackBar(content: Text('重命名失败：$e')));
                    }
                  }
                },
                child: const Text('保存'),
              ),
            ],
          ),
    );
  }

}

/// 子目录行（文件管理器单行风格）
///
/// 方案 A：单行列表视图。单行高度约 72-80px，包含小号文件夹图标、
/// 目录名、书籍数量 chip 和右箭头。
class _DirectoryCard extends StatelessWidget {
  final Directory directory;
  final bool isBrowsing;
  final bool isSelected;
  final int childCount;
  final int bookCount;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _DirectoryCard({
    required this.directory,
    required this.isBrowsing,
    this.isSelected = false,
    this.childCount = 0,
    this.bookCount = 0,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color:
              isSelected
                  ? theme.colorScheme.secondary.withValues(alpha: 0.12)
                  : isBrowsing
                  ? theme.colorScheme.primary.withValues(alpha: 0.08)
                  : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            // 小号文件夹图标
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                isBrowsing ? Icons.folder_open : Icons.folder,
                size: 22,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            // 目录名
            Expanded(
              child: Text(
                directory.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            // 统计 chip
            if (childCount > 0)
              _CountChip(
                count: childCount,
                icon: Icons.folder_outlined,
                color: theme.colorScheme.primary,
                theme: theme,
              ),
            if (bookCount > 0)
              Padding(
                padding: EdgeInsets.only(left: childCount > 0 ? 6 : 0),
                child: _CountChip(
                  count: bookCount,
                  icon: Icons.menu_book_outlined,
                  color: theme.colorScheme.secondary,
                  theme: theme,
                ),
              ),
            const SizedBox(width: 4),
            // 右箭头 / 选中标记
            Icon(
              isSelected ? Icons.check_circle : Icons.chevron_right,
              size: 20,
              color:
                  isSelected
                      ? theme.colorScheme.secondary
                      : theme.colorScheme.onSurface.withValues(alpha: 0.4),
            ),
          ],
        ),
      ),
    );
  }
}

/// 数量 chip 组件
class _CountChip extends StatelessWidget {
  final int count;
  final IconData icon;
  final Color color;
  final ThemeData theme;

  const _CountChip({
    required this.count,
    required this.icon,
    required this.color,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Text(
            '$count',
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// 书籍磁贴（书籍图标）
class _BookTile extends ConsumerWidget {
  final BookUiModel book;
  final VoidCallback onTap;
  final VoidCallback onMove;
  final VoidCallback? onDelete;
  final bool isGrid;
  final BookshelfDensity density;

  const _BookTile({
    super.key,
    required this.onMove,
    required this.book,
    required this.onTap,
    this.onDelete,
    this.isGrid = true,
    this.density = BookshelfDensity.comfortable,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isGrid) {
      return _buildListTile(context, ref);
    }
    return _buildGridTile(context, ref);
  }

  Widget _buildListTile(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final selectedBooks = ref.watch(selectedBooksProvider);
    final isSelected = selectedBooks.contains(book.id);
    final isSelecting = selectedBooks.isNotEmpty;
    final progress = book.readingProgress.clamp(0.0, 1.0);

    final tile = GestureDetector(
      onTap: () {
        if (isSelecting) {
          ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
        } else {
          onTap();
        }
      },
      onLongPress: () {
        ref.read(selectedDirectoriesProvider.notifier).state = {};
        ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color:
              isSelected
                  ? theme.colorScheme.secondary.withValues(alpha: 0.10)
                  : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            // 封面缩略图 + 格式徽章
            Stack(
              children: [
                SizedBox(
                  width: 40,
                  height: 56,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: BookCover(book: book, isGridView: true),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: _buildCompactFormatBadge(),
                ),
              ],
            ),
            const SizedBox(width: 12),
            // 文字信息
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 3),
                  // 文件信息：格式 · 大小 · 页数
                  Text(
                    _buildFileInfo(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                      fontSize: 10,
                    ),
                  ),
                  const SizedBox(height: 4),
                  // 进度条
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 3,
                            backgroundColor: theme.colorScheme.outline
                                .withValues(alpha: 0.15),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              progress > 0
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.outline.withValues(alpha: 0.3),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${(progress * 100).toInt()}%',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color:
                              progress > 0
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurface.withValues(alpha: 
                                    0.4,
                                  ),
                          fontWeight: FontWeight.w500,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            if (isSelected)
              Icon(
                Icons.check_circle,
                color: theme.colorScheme.secondary,
                size: 22,
              )
            else
              Icon(
                Icons.chevron_right,
                size: 20,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
              ),
          ],
        ),
      ),
    );

    if (isSelecting || onDelete == null) return tile;
    return Slidable(
      endActionPane: ActionPane(
        motion: const ScrollMotion(),
        extentRatio: 0.28,
        children: [
          SlidableAction(
            onPressed: (_) => onDelete!(),
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
            icon: Icons.delete_outline,
            label: '删除',
          ),
        ],
      ),
      child: tile,
    );
  }

  /// 构建文件信息字符串：格式 · 大小 · 页数
  String _buildFileInfo() {
    final parts = <String>[];
    parts.add(book.format.displayName);
    if (book.fileSize > 0) {
      parts.add(_formatFileSize(book.fileSize));
    }
    if (book.pageCount != null && book.pageCount! > 0) {
      parts.add('${book.pageCount}页');
    }
    return parts.join(' · ');
  }

  /// 格式化文件大小
  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  Widget _buildGridTile(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final selectedBooks = ref.watch(selectedBooksProvider);
    final isSelected = selectedBooks.contains(book.id);
    final isSelecting = selectedBooks.isNotEmpty;

    // 根据密度决定是否显示标题/作者
    final showTitle = density != BookshelfDensity.coverOnly;
    final showAuthor =
        density == BookshelfDensity.comfortable ||
        density == BookshelfDensity.adaptive;
    final showProgress = density == BookshelfDensity.comfortable;
    final showCorner = density != BookshelfDensity.coverOnly;

    return GestureDetector(
      onTap: () {
        if (isSelecting) {
          ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
        } else {
          onTap();
        }
      },
      onLongPress: () {
        ref.read(selectedDirectoriesProvider.notifier).state = {};
        ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
      },
      child: Container(
        decoration: BoxDecoration(
          color:
              isSelected
                  ? theme.colorScheme.secondary.withValues(alpha: 0.18)
                  : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color:
                isSelected
                    ? theme.colorScheme.secondary
                    : theme.colorScheme.outline.withValues(alpha: 0.15),
            width: isSelected ? 1.5 : 0.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 封面区域
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.vertical(
                      top: const Radius.circular(7),
                      bottom: Radius.circular(showTitle ? 0 : 7),
                    ),
                    child: BookCover(book: book, isGridView: true),
                  ),
                  if (showCorner)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Icon(
                          Icons.menu_book,
                          size: 12,
                          color: theme.colorScheme.secondary,
                        ),
                      ),
                    ),
                  // 格式徽章（右下角，与 BookCard 统一）
                  Positioned(right: 4, bottom: 4, child: _buildFormatBadge()),
                  if (isSelected)
                    Positioned(
                      left: 4,
                      top: 4,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.secondary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.check,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  if (showProgress && book.readingProgress > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        height: 3,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.outline.withValues(alpha: 0.2),
                        ),
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: book.readingProgress.clamp(0.0, 1.0),
                          child: Container(color: theme.colorScheme.primary),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (showTitle)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (showAuthor)
                      Text(
                        book.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                          fontSize: 10,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 网格模式格式徽章
  Widget _buildFormatBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        book.formatDisplayName,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  /// 列表模式紧凑格式徽章
  Widget _buildCompactFormatBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        book.formatDisplayName,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 7,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// 书籍封面（用于 _BookTile）
class BookCover extends StatelessWidget {
  final BookUiModel book;
  final bool isGridView;
  const BookCover({super.key, required this.book, this.isGridView = true});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (book.coverPath != null && book.coverPath!.isNotEmpty) {
      return Image.file(
        File(book.coverPath!),
        fit: BoxFit.cover,
        cacheWidth: 240,
        errorBuilder: (_, __, ___) => _placeholder(theme),
      );
    }
    return _placeholder(theme);
  }

  Widget _placeholder(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.colorScheme.primary.withValues(alpha: 0.3),
            theme.colorScheme.secondary.withValues(alpha: 0.3),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.menu_book,
            size: 24,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 2),
          Text(
            book.formatDisplayName,
            style: TextStyle(
              fontSize: 8,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// 选择目标目录，可逐层进入子目录。
class _MoveBooksDialog extends ConsumerStatefulWidget {
  const _MoveBooksDialog({
    required this.bookIds,
    required this.sourceDirectoryId,
  });

  final Set<String> bookIds;
  final String? sourceDirectoryId;

  @override
  ConsumerState<_MoveBooksDialog> createState() => _MoveBooksDialogState();
}

class _MoveBooksDialogState extends ConsumerState<_MoveBooksDialog> {
  final _path = <Directory>[];
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final target = _path.lastOrNull;
    final dirs =
        target == null
            ? ref.watch(rootDirectoriesProvider)
            : ref.watch(childDirectoriesProvider(target.id));
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: Text('移动 ${widget.bookIds.length} 本书到目录'),
        content: SizedBox(
          width: double.maxFinite,
          // 内容高度受屏幕约束，避免小屏或长目录列表在 Column 内溢出。
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.5,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (target != null)
                  ListTile(
                    leading: const Icon(Icons.arrow_upward),
                    title: Text(_path.map((dir) => dir.name).join(' / ')),
                    subtitle: const Text('返回上一级'),
                    onTap: _saving ? null : () => setState(_path.removeLast),
                  ),
                Flexible(
                  child: dirs.when(
                    loading:
                        () => const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Text('加载失败：$e'),
                    data:
                        (items) =>
                            items.isEmpty
                                ? Text(target == null ? '暂无可用目录' : '没有子目录')
                                : ListView.builder(
                                  shrinkWrap: true,
                                  itemCount: items.length,
                                  itemBuilder: (context, index) {
                                    final dir = items[index];
                                    return ListTile(
                                      leading: const Icon(Icons.folder),
                                      title: Text(dir.name),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap:
                                          _saving
                                              ? null
                                              : () => setState(
                                                () => _path.add(dir),
                                              ),
                                    );
                                  },
                                ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed:
                _saving ||
                        target == null ||
                        target.id == widget.sourceDirectoryId
                    ? null
                    : () => _move(target.id),
            child: const Text('移到此目录'),
          ),
        ],
      ),
    );
  }

  Future<void> _move(String targetDirectoryId) async {
    setState(() => _saving = true);
    try {
      final db = await ref.read(dbProvider.future);
      await db.moveBooksToDirectory(
        widget.bookIds,
        sourceDirectoryId: widget.sourceDirectoryId,
        targetDirectoryId: targetDirectoryId,
      );
      if (!mounted) return;
      final selection = ref.read(selectedBooksProvider.notifier);
      for (final id in widget.bookIds) {
        selection.removeFromSelection(id);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已移动 ${widget.bookIds.length} 本书')),
      );
      if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('移动失败：$e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

/// 重复文件检测对话框
class _DuplicateFilesDialog extends ConsumerStatefulWidget {
  const _DuplicateFilesDialog();

  @override
  ConsumerState<_DuplicateFilesDialog> createState() =>
      _DuplicateFilesDialogState();
}

class _DuplicateFilesDialogState extends ConsumerState<_DuplicateFilesDialog> {
  bool _loading = true;
  Map<String, List<BookUiModel>> _duplicates = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDuplicates();
  }

  Future<void> _loadDuplicates() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final db = await ref.read(dbProvider.future);
      final raw = await db.getDuplicateBooks();
      final mapped = <String, List<BookUiModel>>{};
      raw.forEach((hash, books) {
        mapped[hash] = books.map((b) => BookUiModel.fromTable(b)).toList();
      });
      if (mounted) {
        setState(() {
          _duplicates = mapped;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groupCount = _duplicates.length;
    final totalDuplicates = _duplicates.values.fold<int>(
      0,
      (sum, list) => sum + (list.length > 1 ? list.length - 1 : 0),
    );

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.content_copy, size: 22),
          SizedBox(width: 8),
          Text('重复文件检测'),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child:
            _loading
                ? const SizedBox(
                  height: 200,
                  child: Center(child: CircularProgressIndicator()),
                )
                : _error != null
                ? SizedBox(
                  height: 120,
                  child: Center(child: Text('加载失败：$_error')),
                )
                : _duplicates.isEmpty
                ? SizedBox(
                  height: 120,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 48,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 12),
                      const Text('未发现重复文件'),
                    ],
                  ),
                )
                : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.tertiaryContainer.withValues(alpha: 
                          0.3,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '发现 $groupCount 组重复，共 $totalDuplicates 个可清理文件',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: _duplicates.length,
                        itemBuilder: (context, index) {
                          final hash = _duplicates.keys.elementAt(index);
                          final books = _duplicates[hash]!;
                          return _DuplicateGroupCard(
                            books: books,
                            onDelete: (bookId) async {
                              try {
                                final db = await ref.read(dbProvider.future);
                                await db.deleteBook(bookId);
                                await _loadDuplicates();
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('删除失败：$e')),
                                  );
                                }
                              }
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

/// 单组重复文件卡片
class _DuplicateGroupCard extends StatelessWidget {
  final List<BookUiModel> books;
  final void Function(String bookId) onDelete;

  const _DuplicateGroupCard({required this.books, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final first = books.first;
    // 推荐保留：最早添加（列表第一个）
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              first.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${first.author} · ${first.formatDisplayName} · ${first.fileSizeDisplay}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '共 ${books.length} 份 · 建议保留最早添加',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            for (int i = 0; i < books.length; i++)
              _DuplicateBookRow(
                book: books[i],
                isRecommended: i == 0,
                onDelete: () => onDelete(books[i].id),
              ),
          ],
        ),
      ),
    );
  }
}

class _DuplicateBookRow extends StatelessWidget {
  final BookUiModel book;
  final bool isRecommended;
  final VoidCallback onDelete;

  const _DuplicateBookRow({
    required this.book,
    required this.isRecommended,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String two(int n) => n.toString().padLeft(2, '0');
    final addedAt =
        '${book.addedAt.year}-${two(book.addedAt.month)}-${two(book.addedAt.day)}';
    final progress = '${(book.readingProgress * 100).toInt()}%';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            isRecommended ? Icons.check_circle : Icons.copy,
            size: 16,
            color: isRecommended ? theme.colorScheme.primary : null,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '添加于 $addedAt · 进度 $progress',
              style: theme.textTheme.bodySmall?.copyWith(
                color:
                    isRecommended
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurface.withValues(alpha: 0.7),
                fontWeight: isRecommended ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
          if (!isRecommended)
            IconButton(
              icon: Icon(
                Icons.delete_outline,
                size: 18,
                color: theme.colorScheme.error,
              ),
              tooltip: '删除此重复项',
              onPressed: () {
                showDialog(
                  context: context,
                  builder:
                      (ctx) => AlertDialog(
                        title: const Text('删除重复项'),
                        content: Text(
                          '确定删除《${book.title}》的此份重复记录吗？\n文件本身不会被删除，仅移除库中记录。',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('取消'),
                          ),
                          FilledButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              onDelete();
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: theme.colorScheme.error,
                            ),
                            child: const Text('删除'),
                          ),
                        ],
                      ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// 导入历史对话框，撤销使用展示时取得的同一个批次对象。
class _ImportHistoryDialog extends ConsumerStatefulWidget {
  const _ImportHistoryDialog();

  @override
  ConsumerState<_ImportHistoryDialog> createState() =>
      _ImportHistoryDialogState();
}

class _ImportHistoryDialogState extends ConsumerState<_ImportHistoryDialog> {
  bool _loading = true;
  List<ImportBatch> _batches = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final db = await ref.read(dbProvider.future);
      final batches = await db.getImportBatches();
      if (mounted) {
        setState(() {
          _batches = batches;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  String _formatSize(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  String _formatDateTime(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  Future<void> _undoBatch(ImportBatch batch) async {
    try {
      final db = await ref.read(dbProvider.future);
      final deleted = await db.undoImportBatch(batch);
      if (mounted) {
        ref.invalidate(recentBooksProvider);
        ref.invalidate(favoriteBooksProvider);
        await _loadHistory();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已撤销导入，删除 ${deleted.length} 本书')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('撤销失败：$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.history, size: 22),
          SizedBox(width: 8),
          Text('导入历史'),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child:
            _loading
                ? const SizedBox(
                  height: 200,
                  child: Center(child: CircularProgressIndicator()),
                )
                : _error != null
                ? SizedBox(
                  height: 120,
                  child: Center(child: Text('加载失败：$_error')),
                )
                : _batches.isEmpty
                ? SizedBox(
                  height: 120,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.inbox_outlined,
                        size: 48,
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                      ),
                      const SizedBox(height: 12),
                      const Text('暂无导入记录'),
                    ],
                  ),
                )
                : ListView.builder(
                  shrinkWrap: true,
                  itemCount: _batches.length,
                  itemBuilder: (context, index) {
                    final batch = _batches[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Text(
                            '${batch.bookCount}',
                            style: TextStyle(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        title: Text(_formatDateTime(batch.batchTime)),
                        subtitle: Text(
                          '${batch.bookCount} 本书 · ${_formatSize(batch.totalSize)}',
                          style: theme.textTheme.bodySmall,
                        ),
                        trailing: TextButton.icon(
                          icon: Icon(
                            Icons.undo,
                            size: 18,
                            color: theme.colorScheme.error,
                          ),
                          label: Text(
                            '撤销',
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                          onPressed: () {
                            showDialog(
                              context: context,
                              builder:
                                  (ctx) => AlertDialog(
                                    title: const Text('撤销导入'),
                                    content: Text(
                                      '${batch.sessionId == null ? "此旧批次按添加时间归组。\n" : ""}'
                                      '将删除所示 ${batch.bookCount} 本书及其书签、高亮等数据，且不可恢复。'
                                      '重复书籍既有记录和目录关联不会被撤销。',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(ctx),
                                        child: const Text('取消'),
                                      ),
                                      FilledButton(
                                        onPressed: () {
                                          Navigator.pop(ctx);
                                          _undoBatch(batch);
                                        },
                                        style: FilledButton.styleFrom(
                                          backgroundColor:
                                              theme.colorScheme.error,
                                        ),
                                        child: const Text('撤销导入'),
                                      ),
                                    ],
                                  ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

/// 存储用量统计对话框
class _StorageStatsDialog extends ConsumerStatefulWidget {
  const _StorageStatsDialog();

  @override
  ConsumerState<_StorageStatsDialog> createState() =>
      _StorageStatsDialogState();
}

class _StorageStatsDialogState extends ConsumerState<_StorageStatsDialog> {
  bool _loading = true;
  ({int totalBooks, int totalSize, Map<int, ({int count, int size})> byFormat})?
  _stats;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final db = await ref.read(dbProvider.future);
      final stats = await db.getStorageStats();
      if (mounted) {
        setState(() {
          _stats = stats;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.storage, size: 22),
          SizedBox(width: 8),
          Text('存储统计'),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child:
            _loading
                ? const SizedBox(
                  height: 200,
                  child: Center(child: CircularProgressIndicator()),
                )
                : _error != null
                ? SizedBox(
                  height: 120,
                  child: Center(child: Text('加载失败：$_error')),
                )
                : _stats == null || _stats!.totalBooks == 0
                ? SizedBox(
                  height: 120,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.inbox_outlined,
                        size: 48,
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                      ),
                      const SizedBox(height: 12),
                      const Text('暂无数据'),
                    ],
                  ),
                )
                : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 总览卡片
                    Container(
                      padding: const EdgeInsets.all(14),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer.withValues(alpha: 
                          0.4,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '总书籍数',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.6),
                                  ),
                                ),
                                Text(
                                  '${_stats!.totalBooks}',
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 36,
                            color: theme.colorScheme.outline.withValues(alpha: 0.2),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(left: 14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '总占用空间',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.6),
                                    ),
                                  ),
                                  Text(
                                    _formatSize(_stats!.totalSize),
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '按格式分布',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    // 按格式分布的进度条
                    for (final entry in _stats!.byFormat.entries)
                      _FormatStatBar(
                        formatIndex: entry.key,
                        count: entry.value.count,
                        size: entry.value.size,
                        totalSize: _stats!.totalSize,
                        formatSize: _formatSize,
                      ),
                  ],
                ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

class _FormatStatBar extends StatelessWidget {
  final int formatIndex;
  final int count;
  final int size;
  final int totalSize;
  final String Function(int) formatSize;

  const _FormatStatBar({
    required this.formatIndex,
    required this.count,
    required this.size,
    required this.totalSize,
    required this.formatSize,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final format = BookFormat.fromValue(formatIndex);
    final percent = totalSize > 0 ? size / totalSize : 0.0;
    // 为不同格式分配颜色
    final color = _formatColor(format, theme);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                format.displayName,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$count 本',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
              const Spacer(),
              Text(
                formatSize(size),
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '${(percent * 100).toStringAsFixed(1)}%',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: percent,
              minHeight: 6,
              backgroundColor: theme.colorScheme.outline.withValues(alpha: 0.1),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }

  Color _formatColor(BookFormat format, ThemeData theme) {
    switch (format) {
      case BookFormat.epub:
        return Colors.green;
      case BookFormat.pdf:
        return Colors.red;
      case BookFormat.mobi:
      case BookFormat.azw3:
        return Colors.orange;
      case BookFormat.txt:
        return Colors.blueGrey;
      case BookFormat.comic:
        return Colors.purple;
      case BookFormat.fb2:
        return Colors.teal;
      case BookFormat.docx:
        return Colors.indigo;
      default:
        return theme.colorScheme.primary;
    }
  }
}
