import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/database.dart'
    show Bookshelve, Directory, BookshelvesCompanion, DirectoriesCompanion;
import '../../models/book.dart';
import '../../state/library_state.dart';
import '../../state/settings_state.dart';
import '../widgets/book_card.dart';
import '../widgets/book_grid.dart';
import '../widgets/bookshelf_settings.dart';
import '../widgets/directory_tree.dart';
import '../widgets/empty_library.dart';
import '../widgets/import_dialog.dart';
import 'category_browser_page.dart' show browsingSubDirectoryProvider;

/// 当前选中的分类 ID（null 表示"全部"）
final selectedCategoryProvider = StateProvider<String?>((ref) => null);

class BookshelfPage extends ConsumerWidget {
  const BookshelfPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedBooks = ref.watch(selectedBooksProvider);
    final isSelecting = selectedBooks.isNotEmpty;
    final isGrid = ref.watch(pageLayoutModeProvider);
    final selectedCategory = ref.watch(selectedCategoryProvider);
    // 显式 watch 设置 provider，确保设置变化时重建
    ref.watch(bookshelfDensityProvider);
    ref.watch(bookshelfGroupProvider);
    ref.watch(bookshelfSortOrderProvider);

    return Scaffold(
      appBar: isSelecting
          ? _buildSelectionAppBar(context, ref, selectedBooks, isGrid)
          : _buildMainAppBar(context, ref, isGrid),
      body: Column(
        children: [
          // 分类标签栏（固定顶部）
          _buildCategoryTabs(context, ref, selectedCategory),
          // 内容区域：选中分类时使用左树右书布局
          Expanded(
            child: selectedCategory == null
                ? _buildAllBooksView(context, ref, isGrid)
                : _CategoryBrowserLayout(directoryId: selectedCategory),
          ),
        ],
      ),
      floatingActionButton: isSelecting
          ? null
          : FloatingActionButton(
              onPressed: () => _showImportDialog(context, selectedCategory),
              child: const Icon(Icons.add),
            ),
    );
  }

  // ============================================================
  // 分类标签栏
  // ============================================================

  Widget _buildCategoryTabs(BuildContext context, WidgetRef ref, String? selectedCategory) {
    final theme = Theme.of(context);
    final dirsAsync = ref.watch(rootDirectoriesProvider);

    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outline.withOpacity(0.08), width: 1),
        ),
      ),
      child: dirsAsync.when(
        data: (directories) {
          return ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              _buildCategoryTab(
                context, ref, theme,
                id: null, label: '全部',
                isSelected: selectedCategory == null,
                onTap: () {
                  ref.read(selectedCategoryProvider.notifier).state = null;
                  ref.read(browsingSubDirectoryProvider.notifier).state = null;
                },
              ),
              for (final dir in directories)
                _buildCategoryTab(
                  context, ref, theme,
                  id: dir.id, label: dir.name,
                  isSelected: selectedCategory == dir.id,
                  onTap: () {
                    // 内部切换到分类浏览布局（不 push 新页面）
                    ref.read(selectedCategoryProvider.notifier).state = dir.id;
                    ref.read(browsingSubDirectoryProvider.notifier).state = null;
                  },
                  onLongPress: () => _showCategoryActions(context, ref, dir),
                ),
              if (directories.length < 20)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: InkWell(
                    onTap: () => _showCreateCategoryDialog(context, ref),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        border: Border.all(color: theme.colorScheme.primary.withOpacity(0.3)),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add, size: 16, color: theme.colorScheme.primary),
                          const SizedBox(width: 4),
                          Text('新建', style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                          )),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
        loading: () => const Center(child: SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))),
        error: (_, __) => const SizedBox.shrink(),
      ),
    );
  }

  Widget _buildCategoryTab(
    BuildContext context, WidgetRef ref, ThemeData theme, {
    required String? id,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    return GestureDetector(
      onLongPress: onLongPress,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        margin: const EdgeInsets.only(right: 8),
        decoration: BoxDecoration(
          color: isSelected ? theme.colorScheme.primary.withOpacity(0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: isSelected ? Border.all(color: theme.colorScheme.primary.withOpacity(0.3)) : null,
        ),
        child: Center(
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurface.withOpacity(0.7),
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // "全部" 视图：纯书籍网格
  // ============================================================

  Widget _buildAllBooksView(BuildContext context, WidgetRef ref, bool isGrid) {
    final theme = Theme.of(context);
    final density = ref.watch(bookshelfDensityProvider);
    final groupMode = ref.watch(bookshelfGroupProvider);
    final sortDesc = ref.watch(bookshelfSortOrderProvider);
    final booksAsync = ref.watch(allBooksProvider);

    return booksAsync.when(
      data: (books) {
        if (books.isEmpty) {
          return EmptyLibrary(onImport: () => _showImportDialog(context, null));
        }
        return _buildBookGridWithBottomBar(
          context, ref, books, isGrid, density, groupMode, sortDesc,
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
            const SizedBox(height: 16),
            Text('加载失败', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => ref.invalidate(allBooksProvider),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 通用书籍网格（带选择模式底部栏）
  // ============================================================

  Widget _buildBookGridWithBottomBar(
    BuildContext context, WidgetRef ref,
    List<BookUiModel> books, bool isGrid,
    BookshelfDensity density, BookshelfGroupMode groupMode, bool sortDesc,
  ) {
    final selectedBooks = ref.watch(selectedBooksProvider);
    final isSelecting = selectedBooks.isNotEmpty;
    final sorted = _sortBooks(books, sortDesc);

    return Stack(
      children: [
        BookGrid(
          books: sorted,
          isGridView: isGrid,
          density: density,
          groupMode: groupMode,
          sortDescending: sortDesc,
        ),
        if (isSelecting)
          Positioned(
            left: 0, right: 0, bottom: 0,
            child: _BottomActionBar(
              selectedCount: selectedBooks.length,
              onCancel: () => ref.read(selectedBooksProvider.notifier).clearSelection(),
              onSelectAll: () {
                if (selectedBooks.length == sorted.length) {
                  ref.read(selectedBooksProvider.notifier).clearSelection();
                } else {
                  for (final b in sorted) {
                    if (!selectedBooks.contains(b.id)) {
                      ref.read(selectedBooksProvider.notifier).toggleSelection(b.id);
                    }
                  }
                }
              },
              onDelete: () => _confirmDeleteSelected(context, ref, selectedBooks),
            ),
          ),
      ],
    );
  }

  List<BookUiModel> _sortBooks(List<BookUiModel> books, bool sortDesc) {
    final sorted = List<BookUiModel>.from(books);
    sorted.sort((a, b) => sortDesc ? -a.title.compareTo(b.title) : a.title.compareTo(b.title));
    return sorted;
  }

  void _confirmDeleteSelected(
    BuildContext context, WidgetRef ref, Set<String> selectedBooks,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除书籍'),
        content: Text('确定要删除选中的 ${selectedBooks.length} 本书籍吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () async {
              try {
                final db = await ref.read(dbProvider.future);
                for (final bookId in selectedBooks) {
                  await db.deleteBook(bookId);
                }
                ref.read(selectedBooksProvider.notifier).clearSelection();
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('已删除 ${selectedBooks.length} 本书籍')),
                  );
                }
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('删除失败：$e')),
                  );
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

  // ============================================================
  // AppBar
  // ============================================================

  PreferredSizeWidget _buildMainAppBar(BuildContext context, WidgetRef ref, bool isGrid) {
    return AppBar(
      title: const Text('书架'),
      actions: [
        IconButton(
          icon: Icon(isGrid ? Icons.view_list : Icons.grid_view),
          onPressed: () => ref.read(pageLayoutModeProvider.notifier).toggle(),
        ),
        IconButton(
          icon: const Icon(Icons.tune),
          onPressed: () => showModalBottomSheet(
            context: context,
            builder: (_) => const BookshelfSettingsSheet(),
          ),
        ),
      ],
    );
  }

  PreferredSizeWidget _buildSelectionAppBar(BuildContext context, WidgetRef ref, Set<String> selectedBooks, bool isGrid) {
    final theme = Theme.of(context);
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.close),
        onPressed: () => ref.read(selectedBooksProvider.notifier).clearSelection(),
      ),
      title: Text('已选择 ${selectedBooks.length} 本'),
      actions: [
        if (selectedBooks.length == 1)
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              final bookId = selectedBooks.first;
              final currentCategory = ref.read(selectedCategoryProvider);
              final booksAsync = currentCategory == null
                  ? ref.read(allBooksProvider)
                  : ref.read(directoryBooksProvider(currentCategory));
              booksAsync.whenData((books) {
                final book = books.where((b) => b.id == bookId).firstOrNull;
                if (book != null) {
                  switch (value) {
                    case 'rename':
                      _showRenameBookDialog(context, ref, book);
                      break;
                    case 'move':
                      _showMoveBookToCategoryDialog(context, ref, book);
                      break;
                  }
                }
              });
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'rename', child: ListTile(
                leading: Icon(Icons.edit), title: Text('重命名'), contentPadding: EdgeInsets.zero,
              )),
              const PopupMenuItem(value: 'move', child: ListTile(
                leading: Icon(Icons.drive_file_move), title: Text('移动到分类'), contentPadding: EdgeInsets.zero,
              )),
            ],
          ),
        IconButton(
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _confirmDeleteSelected(context, ref, selectedBooks),
        ),
      ],
    );
  }

  // ============================================================
  // 分类管理 Dialogs
  // ============================================================

  void _showCreateCategoryDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新建分类'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '输入分类名称',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (value) => _performCreateCategory(ctx, ref, controller),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () => _performCreateCategory(ctx, ref, controller),
            child: const Text('创建'),
          ),
        ],
      ),
    );
  }

  Future<void> _performCreateCategory(
    BuildContext ctx, WidgetRef ref, TextEditingController controller,
  ) async {
    final name = controller.text.trim();
    if (name.isEmpty) return;
    try {
      final db = await ref.read(dbProvider.future);
      await db.insertDirectory(DirectoriesCompanion.insert(
        name: name,
        parentId: const Value(null),
      ));
      if (ctx.mounted) {
        Navigator.of(ctx).pop();
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('已创建分类"$name"')));
      }
    } catch (e) {
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('创建失败：$e')));
      }
    }
  }

  void _showCategoryActions(BuildContext context, WidgetRef ref, Directory dir) {
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(dir.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        children: [
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              ref.read(selectedCategoryProvider.notifier).state = dir.id;
              ref.read(browsingSubDirectoryProvider.notifier).state = null;
            },
            child: const ListTile(
              leading: Icon(Icons.folder_open),
              title: Text('打开该分类'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              _showRenameCategoryDialog(context, ref, dir);
            },
            child: const ListTile(
              leading: Icon(Icons.edit),
              title: Text('重命名'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              _showCreateChildDirectoryDialog(context, ref, dir);
            },
            child: const ListTile(
              leading: Icon(Icons.create_new_folder_outlined),
              title: Text('新建子目录'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              _confirmDeleteCategory(context, ref, dir);
            },
            child: const ListTile(
              leading: Icon(Icons.delete_outline, color: Colors.red),
              title: Text('删除', style: TextStyle(color: Colors.red)),
              subtitle: Text('将删除子目录、书架及关联'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }

  void _showRenameCategoryDialog(BuildContext context, WidgetRef ref, Directory dir) {
    final controller = TextEditingController(text: dir.name);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名分类'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '输入新名称',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (value) => _performRenameCategory(ctx, ref, dir, controller),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () => _performRenameCategory(ctx, ref, dir, controller),
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  Future<void> _performRenameCategory(
    BuildContext ctx, WidgetRef ref, Directory dir, TextEditingController controller,
  ) async {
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
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('已重命名为"$newName"')));
      }
    } catch (e) {
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('重命名失败：$e')));
      }
    }
  }

  void _showCreateChildDirectoryDialog(BuildContext context, WidgetRef ref, Directory parent) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('在"${parent.name}"下新建子目录'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '输入子目录名称',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (value) => _performCreateChild(ctx, ref, parent, controller),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () => _performCreateChild(ctx, ref, parent, controller),
            child: const Text('创建'),
          ),
        ],
      ),
    );
  }

  Future<void> _performCreateChild(
    BuildContext ctx, WidgetRef ref, Directory parent, TextEditingController controller,
  ) async {
    final name = controller.text.trim();
    if (name.isEmpty) return;
    try {
      final db = await ref.read(dbProvider.future);
      await db.insertDirectory(DirectoriesCompanion.insert(
        name: name,
        parentId: Value(parent.id),
      ));
      if (ctx.mounted) {
        Navigator.of(ctx).pop();
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('已创建子目录"$name"')));
      }
    } catch (e) {
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('创建失败：$e')));
      }
    }
  }

  void _confirmDeleteCategory(BuildContext context, WidgetRef ref, Directory dir) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除分类'),
        content: Text('确定要删除分类"${dir.name}"吗？\n\n该分类下的所有子目录、书架和关联关系都会被清除。'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () async {
              try {
                final db = await ref.read(dbProvider.future);
                await db.deleteDirectoryWithContents(dir.id);
                if (ref.read(selectedCategoryProvider) == dir.id) {
                  ref.read(selectedCategoryProvider.notifier).state = null;
                }
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('已删除分类"${dir.name}"')),
                  );
                }
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('删除失败：$e')),
                  );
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

  void _showImportDialog(BuildContext context, String? targetDirId) {
    showDialog(
      context: context,
      builder: (_) => ImportDialog(targetDirectoryId: targetDirId),
    );
  }

  // ============================================================
  // 书籍重命名/移动
  // ============================================================

  void _showRenameBookDialog(BuildContext context, WidgetRef ref, BookUiModel book) {
    final controller = TextEditingController(text: book.title);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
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
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text('已重命名为"$newTitle"')),
                );
              }
            } catch (e) {
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text('重命名失败：$e')),
                );
              }
            }
          },
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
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
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('重命名失败：$e')),
                  );
                }
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  void _showMoveBookToCategoryDialog(BuildContext context, WidgetRef ref, BookUiModel book) {
    showDialog(
      context: context,
      builder: (ctx) => _MoveBookDialog(book: book),
    );
  }
}

/// 分类浏览布局：左栏子目录树 + 右栏书籍内容（始终使用左树右书布局）
class _CategoryBrowserLayout extends ConsumerWidget {
  final String directoryId;
  const _CategoryBrowserLayout({required this.directoryId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _WideLayout(directoryId: directoryId);
  }
}

class _WideLayout extends ConsumerWidget {
  final String directoryId;
  const _WideLayout({required this.directoryId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dirAsync = ref.watch(directoryByIdProvider(directoryId));
    final childrenAsync = ref.watch(childDirectoriesProvider(directoryId));
    final browsingSubId = ref.watch(browsingSubDirectoryProvider);
    final rightDirId = browsingSubId ?? directoryId;
    final rightDirAsync = ref.watch(directoryByIdProvider(rightDirId));
    final booksAsync = ref.watch(directoryBooksProvider(rightDirId));

    return dirAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('加载分类失败：$e')),
      data: (dir) {
        if (dir == null) return const Center(child: Text('分类不存在'));
        return _UnifiedContentPanel(
          currentDir: dir,
          rightDirId: rightDirId,
          rightDirAsync: rightDirAsync,
          childrenAsync: childrenAsync,
          booksAsync: booksAsync,
        );
      },
    );
  }
}

/// 统一内容面板：子目录 + 书籍在同一个滚动区域中显示
/// 目录用文件夹图标，书籍用书籍图标，便于用户快速识别和操作
class _UnifiedContentPanel extends ConsumerWidget {
  final Directory currentDir;
  final String rightDirId;
  final AsyncValue<Directory?> rightDirAsync;
  final AsyncValue<List<Directory>> childrenAsync;
  final AsyncValue<List<BookUiModel>> booksAsync;

  const _UnifiedContentPanel({
    required this.currentDir,
    required this.rightDirId,
    required this.rightDirAsync,
    required this.childrenAsync,
    required this.booksAsync,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isBrowsingSub = rightDirId != currentDir.id;
    final isGrid = ref.watch(pageLayoutModeProvider);
    final density = ref.watch(bookshelfDensityProvider);
    final sortDesc = ref.watch(bookshelfSortOrderProvider);
    ref.watch(bookshelfGroupProvider);
    final dirName = isBrowsingSub
        ? (rightDirAsync.valueOrNull?.name ?? currentDir.name)
        : currentDir.name;

    final childCount = childrenAsync.valueOrNull?.length ?? 0;
    final bookCount = booksAsync.valueOrNull?.length ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(context, ref, theme, isBrowsingSub, dirName, childCount, bookCount, isGrid),
        Expanded(child: _buildContent(context, ref, theme, isGrid, density, sortDesc)),
      ],
    );
  }

  Widget _buildHeader(
    BuildContext context, WidgetRef ref, ThemeData theme,
    bool isBrowsingSub, String dirName, int childCount, int bookCount,
    bool isGrid,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outline.withOpacity(0.08)),
        ),
      ),
      child: Row(
        children: [
          if (isBrowsingSub) ...[
            InkWell(
              onTap: () => ref.read(browsingSubDirectoryProvider.notifier).state = null,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.arrow_back, size: 18, color: theme.colorScheme.primary),
              ),
            ),
            const SizedBox(width: 4),
          ],
          Icon(Icons.folder_outlined, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              dirName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700, color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          // 统计信息
          _buildStatChip(theme, Icons.folder_outlined, childCount, theme.colorScheme.primary),
          const SizedBox(width: 6),
          _buildStatChip(theme, Icons.menu_book_outlined, bookCount, theme.colorScheme.secondary),
          const SizedBox(width: 4),
          // 新建子目录
          InkWell(
            onTap: () => _showCreateChildDialog(context, ref, currentDir),
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.create_new_folder_outlined, size: 18, color: theme.colorScheme.primary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatChip(ThemeData theme, IconData icon, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 3),
          Text('$count',
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              )),
        ],
      ),
    );
  }

  Widget _buildContent(
    BuildContext context, WidgetRef ref, ThemeData theme,
    bool isGrid, BookshelfDensity density, bool sortDesc,
  ) {
    final children = childrenAsync.valueOrNull ?? const <Directory>[];
    final booksRaw = booksAsync.valueOrNull ?? const <BookUiModel>[];
    final sortedBooks = sortDesc
        ? (List<BookUiModel>.from(booksRaw)
          ..sort((a, b) => b.title.compareTo(a.title)))
        : (List<BookUiModel>.from(booksRaw)
          ..sort((a, b) => a.title.compareTo(b.title)));
    final books = sortedBooks;

    final isLoading = childrenAsync.isLoading || booksAsync.isLoading;
    final hasError = childrenAsync.hasError || booksAsync.hasError;

    if (isLoading && children.isEmpty && books.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (hasError && children.isEmpty && books.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 40, color: theme.colorScheme.error),
            const SizedBox(height: 8),
            const Text('加载失败', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                ref.invalidate(childDirectoriesProvider);
                ref.invalidate(directoryBooksProvider);
              },
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }

    if (children.isEmpty && books.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.folder_open, size: 40,
                  color: theme.colorScheme.onSurface.withOpacity(0.2)),
              const SizedBox(height: 8),
              Text('该目录下为空', style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.5))),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _showCreateChildDialog(context, ref, currentDir),
                icon: const Icon(Icons.create_new_folder_outlined, size: 16),
                label: const Text('新建子目录'),
              ),
            ],
          ),
        ),
      );
    }

    // 自适应列数
    final screenWidth = MediaQuery.of(context).size.width;
    final crossAxisCount = _calcColumns(screenWidth, density);
    final crossAspect = _calcAspectForCategory(density, crossAxisCount);

    Widget childTile(int index) {
      if (index < children.length) {
        // 子目录
        return _DirectoryCard(
          directory: children[index],
          isBrowsing: ref.watch(browsingSubDirectoryProvider) == children[index].id,
          onTap: () {
            ref.read(browsingSubDirectoryProvider.notifier).state = children[index].id;
          },
          onLongPress: () => _showSubDirActions(context, ref, children[index]),
        );
      } else {
        // 书籍
        final book = books[index - children.length];
        return _BookTile(
          book: book,
          isGrid: isGrid,
          density: density,
          onTap: () => context.push('/reader/${book.id}'),
          onLongPress: () {
            ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
          },
        );
      }
    }

    if (isGrid) {
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 80),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          childAspectRatio: crossAspect,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
        ),
        itemCount: children.length + books.length,
        itemBuilder: (context, index) => childTile(index),
      );
    } else {
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 80),
        itemCount: children.length + books.length,
        itemBuilder: (context, index) => childTile(index),
      );
    }
  }

  int _calcColumns(double width, BookshelfDensity density) {
    switch (density) {
      case BookshelfDensity.compact:
        if (width < 380) return 3;
        if (width < 600) return 4;
        if (width < 900) return 5;
        return 7;
      case BookshelfDensity.comfortable:
        if (width < 380) return 2;
        if (width < 600) return 3;
        if (width < 900) return 4;
        return 6;
      case BookshelfDensity.coverOnly:
        if (width < 380) return 2;
        if (width < 600) return 3;
        if (width < 900) return 4;
        return 5;
      case BookshelfDensity.adaptive:
        if (width < 380) return 2;
        if (width < 600) return 3;
        if (width < 900) return 4;
        return 6;
    }
  }

  double _calcAspectForCategory(BookshelfDensity density, int columns) {
    switch (density) {
      case BookshelfDensity.compact:
        return columns >= 5 ? 0.5 : 0.62;
      case BookshelfDensity.comfortable:
        return columns >= 4 ? 0.55 : 0.65;
      case BookshelfDensity.coverOnly:
        return columns >= 4 ? 0.58 : 0.68;
      case BookshelfDensity.adaptive:
        return columns >= 4 ? 0.55 : 0.65;
    }
  }

  // ============================================================
  // 子目录操作
  // ============================================================

  void _showSubDirActions(BuildContext context, WidgetRef ref, Directory dir) {
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(dir.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        children: [
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              ref.read(browsingSubDirectoryProvider.notifier).state = dir.id;
            },
            child: const ListTile(
              leading: Icon(Icons.folder_open),
              title: Text('打开该子目录'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              _showRenameSubDirDialog(context, ref, dir);
            },
            child: const ListTile(
              leading: Icon(Icons.edit),
              title: Text('重命名'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              _showCreateChildDialog(context, ref, dir);
            },
            child: const ListTile(
              leading: Icon(Icons.create_new_folder_outlined),
              title: Text('新建子目录'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              _confirmDeleteSubDir(context, ref, dir);
            },
            child: const ListTile(
              leading: Icon(Icons.delete_outline, color: Colors.red),
              title: Text('删除', style: TextStyle(color: Colors.red)),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }

  void _showCreateChildDialog(BuildContext context, WidgetRef ref, Directory parent) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('在"${parent.name}"下新建子目录'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '输入子目录名称',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (value) => _performCreateChildDir(ctx, ref, parent, controller),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () => _performCreateChildDir(ctx, ref, parent, controller),
            child: const Text('创建'),
          ),
        ],
      ),
    );
  }

  Future<void> _performCreateChildDir(
    BuildContext ctx, WidgetRef ref, Directory parent, TextEditingController controller,
  ) async {
    final name = controller.text.trim();
    if (name.isEmpty) return;
    try {
      final db = await ref.read(dbProvider.future);
      await db.insertDirectory(DirectoriesCompanion.insert(
        name: name,
        parentId: Value(parent.id),
      ));
      if (ctx.mounted) {
        Navigator.of(ctx).pop();
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('已创建子目录"$name"')));
      }
    } catch (e) {
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('创建失败：$e')));
      }
    }
  }

  void _showRenameSubDirDialog(BuildContext context, WidgetRef ref, Directory dir) {
    final controller = TextEditingController(text: dir.name);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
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
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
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
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('重命名失败：$e')),
                  );
                }
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteSubDir(BuildContext context, WidgetRef ref, Directory dir) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除子目录'),
        content: Text('确定要删除子目录"${dir.name}"吗？\n\n该子目录下的所有书架和关联关系都会被清除。'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () async {
              try {
                final db = await ref.read(dbProvider.future);
                await db.deleteDirectoryWithContents(dir.id);
                if (ref.read(browsingSubDirectoryProvider) == dir.id) {
                  ref.read(browsingSubDirectoryProvider.notifier).state = null;
                }
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('已删除子目录"${dir.name}"')),
                  );
                }
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('删除失败：$e')),
                  );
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
}

/// 子目录卡片（文件夹图标）
class _DirectoryCard extends StatelessWidget {
  final Directory directory;
  final bool isBrowsing;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _DirectoryCard({
    required this.directory,
    required this.isBrowsing,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        decoration: BoxDecoration(
          color: isBrowsing
              ? theme.colorScheme.primary.withOpacity(0.08)
              : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isBrowsing
                ? theme.colorScheme.primary.withOpacity(0.4)
                : theme.colorScheme.outline.withOpacity(0.15),
            width: isBrowsing ? 1.5 : 0.5,
          ),
        ),
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 文件夹图标
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withOpacity(0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isBrowsing ? Icons.folder_open : Icons.folder,
                size: 40,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            // 目录名
            Text(
              directory.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 书籍磁贴（书籍图标）
class _BookTile extends ConsumerWidget {
  final BookUiModel book;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final bool isGrid;
  final BookshelfDensity density;

  const _BookTile({
    required this.book,
    required this.onTap,
    required this.onLongPress,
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

    return GestureDetector(
      onTap: () {
        if (isSelecting) {
          ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
        } else {
          onTap();
        }
      },
      onLongPress: onLongPress,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.secondary.withOpacity(0.18)
              : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? theme.colorScheme.secondary
                : theme.colorScheme.outline.withOpacity(0.15),
            width: isSelected ? 1.5 : 0.5,
          ),
        ),
        child: Row(
          children: [
            // 封面
            SizedBox(
              width: 50,
              height: 70,
              child: BookCover(book: book, isGridView: true),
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
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withOpacity(0.6),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${(book.readingProgress * 100).toInt()}%',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle, color: theme.colorScheme.secondary),
          ],
        ),
      ),
    );
  }

  Widget _buildGridTile(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final selectedBooks = ref.watch(selectedBooksProvider);
    final isSelected = selectedBooks.contains(book.id);
    final isSelecting = selectedBooks.isNotEmpty;

    // 根据密度决定是否显示标题/作者
    final showTitle = density != BookshelfDensity.coverOnly;
    final showAuthor = density == BookshelfDensity.comfortable || density == BookshelfDensity.adaptive;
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
      onLongPress: onLongPress,
      child: Container(
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.secondary.withOpacity(0.18)
              : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? theme.colorScheme.secondary
                : theme.colorScheme.outline.withOpacity(0.15),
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
                      right: 4, top: 4,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface.withOpacity(0.85),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Icon(
                          Icons.menu_book,
                          size: 12,
                          color: theme.colorScheme.secondary,
                        ),
                      ),
                    ),
                  if (isSelected)
                    Positioned(
                      right: 4, bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.secondary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.check, size: 14, color: Colors.white),
                      ),
                    ),
                  if (showProgress && book.readingProgress > 0)
                    Positioned(
                      left: 0, right: 0, bottom: 0,
                      child: Container(
                        height: 3,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.outline.withOpacity(0.2),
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
                          color: theme.colorScheme.onSurface.withOpacity(0.5),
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
            theme.colorScheme.primary.withOpacity(0.3),
            theme.colorScheme.secondary.withOpacity(0.3),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Icon(Icons.menu_book, size: 32,
          color: theme.colorScheme.onSurface.withOpacity(0.3)),
    );
  }
}

class _NarrowLayout extends ConsumerWidget {
  final String directoryId;
  const _NarrowLayout({required this.directoryId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dirAsync = ref.watch(directoryByIdProvider(directoryId));
    final childrenAsync = ref.watch(childDirectoriesProvider(directoryId));
    final browsingSubId = ref.watch(browsingSubDirectoryProvider);
    final rightDirId = browsingSubId ?? directoryId;
    final rightDirAsync = ref.watch(directoryByIdProvider(rightDirId));
    final booksAsync = ref.watch(directoryBooksProvider(rightDirId));
    final theme = Theme.of(context);

    return dirAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('加载分类失败：$e')),
      data: (dir) {
        if (dir == null) return const Center(child: Text('分类不存在'));
        return CustomScrollView(
          slivers: [
            // 子目录树区域
            SliverToBoxAdapter(
              child: childrenAsync.when(
                data: (children) {
                  if (children.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
                        child: Row(
                          children: [
                            Icon(Icons.account_tree_outlined, size: 14, color: theme.colorScheme.primary),
                            const SizedBox(width: 4),
                            Text('子目录 (${children.length})',
                                style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.primary)),
                            const Spacer(),
                            InkWell(
                              onTap: () => _showCreateDialog(context, ref, dir),
                              borderRadius: BorderRadius.circular(16),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(Icons.add, size: 16, color: theme.colorScheme.primary),
                              ),
                            ),
                          ],
                        ),
                      ),
                      for (final child in children)
                        DirectoryTreeItem(
                          directory: child,
                          depth: 0,
                          isBrowsing: browsingSubId == child.id,
                          onTap: () {
                            ref.read(browsingSubDirectoryProvider.notifier).state = child.id;
                          },
                          onLongPress: () => _showSubDirActions(context, ref, child),
                        ),
                      const Divider(height: 12, thickness: 0.5),
                    ],
                  );
                },
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
              ),
            ),
            // 书籍区域标题
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Row(
                  children: [
                    if (browsingSubId != null) ...[
                      InkWell(
                        onTap: () => ref.read(browsingSubDirectoryProvider.notifier).state = null,
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(Icons.arrow_back, size: 16, color: theme.colorScheme.primary),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Icon(Icons.menu_book_outlined, size: 14, color: theme.colorScheme.secondary),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        browsingSubId != null
                            ? '${rightDirAsync.valueOrNull?.name ?? ''} · 书籍'
                            : '书籍',
                        style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.secondary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text('${booksAsync.valueOrNull?.length ?? 0}',
                        style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurface.withOpacity(0.4))),
                  ],
                ),
              ),
            ),
            // 书籍网格
            booksAsync.when(
              loading: () => const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => SliverFillRemaining(
                child: Center(child: Text('加载失败：$e')),
              ),
              data: (books) {
                if (books.isEmpty) {
                  return SliverFillRemaining(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          '《${rightDirAsync.valueOrNull?.name ?? dir.name}》下暂无书籍',
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ),
                    ),
                  );
                }
                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 80),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      childAspectRatio: 0.58,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final book = books[index];
                        return _NarrowBookCard(
                          book: book,
                          onTap: () => context.push('/reader/${book.id}'),
                          onLongPress: () {
                            ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
                          },
                        );
                      },
                      childCount: books.length,
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  void _showSubDirActions(BuildContext context, WidgetRef ref, Directory dir) {
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(dir.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        children: [
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              ref.read(browsingSubDirectoryProvider.notifier).state = dir.id;
            },
            child: const ListTile(
              leading: Icon(Icons.folder_open),
              title: Text('打开该子目录'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              _showRenameDialog(context, ref, dir);
            },
            child: const ListTile(
              leading: Icon(Icons.edit),
              title: Text('重命名'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              _showDeleteConfirm(context, ref, dir);
            },
            child: const ListTile(
              leading: Icon(Icons.delete_outline, color: Colors.red),
              title: Text('删除', style: TextStyle(color: Colors.red)),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }

  void _showCreateDialog(BuildContext context, WidgetRef ref, Directory parent) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('在"${parent.name}"下新建子目录'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '输入子目录名称',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () async {
              final name = controller.text.trim();
              if (name.isEmpty) return;
              try {
                final db = await ref.read(dbProvider.future);
                await db.insertDirectory(DirectoriesCompanion.insert(
                  name: name,
                  parentId: Value(parent.id),
                ));
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('已创建子目录"$name"')),
                  );
                }
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('创建失败：$e')),
                  );
                }
              }
            },
            child: const Text('创建'),
          ),
        ],
      ),
    );
  }

  void _showRenameDialog(BuildContext context, WidgetRef ref, Directory dir) {
    final controller = TextEditingController(text: dir.name);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名子目录'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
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
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('重命名失败：$e')),
                  );
                }
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  void _showDeleteConfirm(BuildContext context, WidgetRef ref, Directory dir) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除子目录'),
        content: Text('确定要删除"${dir.name}"吗？\n\n将清除子目录下的所有书架和关联。'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () async {
              try {
                final db = await ref.read(dbProvider.future);
                await db.deleteDirectoryWithContents(dir.id);
                if (ref.read(browsingSubDirectoryProvider) == dir.id) {
                  ref.read(browsingSubDirectoryProvider.notifier).state = null;
                }
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('已删除子目录"${dir.name}"')),
                  );
                }
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('删除失败：$e')),
                  );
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
}

/// 书籍网格视图（带长按选择）
class _BooksGridView extends ConsumerWidget {
  final List<BookUiModel> books;
  final void Function(BookUiModel) onLongPress;
  const _BooksGridView({required this.books, required this.onLongPress});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isGrid = ref.watch(pageLayoutModeProvider);
    final density = ref.watch(bookshelfDensityProvider);
    final sortDesc = ref.watch(bookshelfSortOrderProvider);
    final selectedBooks = ref.watch(selectedBooksProvider);
    final isSelecting = selectedBooks.isNotEmpty;

    final sorted = List<BookUiModel>.from(books)
      ..sort((a, b) => sortDesc ? -a.title.compareTo(b.title) : a.title.compareTo(b.title));

    final width = MediaQuery.of(context).size.width;
    // 自适应左栏宽度
    final leftWidth = width < 400 ? 150.0 : (width < 720 ? 180.0 : 240.0);
    final effectiveWidth = width - leftWidth - 1; // 自适应左栏 + 1 divider
    final columns = _calcColumns(effectiveWidth, density);
    final aspect = _calcAspect(density, columns);

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        childAspectRatio: aspect,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: sorted.length,
      itemBuilder: (context, index) {
        final book = sorted[index];
        return BookCard(
          book: book,
          isGridView: isGrid,
          isSelected: selectedBooks.contains(book.id),
          coverOnly: density == BookshelfDensity.coverOnly,
          onTap: () {
            if (isSelecting) {
              ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
            } else {
              context.push('/reader/${book.id}');
            }
          },
          onLongPress: () => onLongPress(book),
        );
      },
    );
  }

  int _calcColumns(double width, BookshelfDensity density) {
    switch (density) {
      case BookshelfDensity.compact:
        if (width < 400) return 4;
        if (width < 700) return 6;
        return 8;
      case BookshelfDensity.comfortable:
        if (width < 400) return 3;
        if (width < 700) return 5;
        return 7;
      case BookshelfDensity.coverOnly:
        if (width < 400) return 3;
        if (width < 700) return 4;
        return 6;
      case BookshelfDensity.adaptive:
        if (width < 400) return 3;
        if (width < 700) return 5;
        return 6;
    }
  }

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
}

/// 窄屏单本书籍卡片
class _NarrowBookCard extends ConsumerWidget {
  final BookUiModel book;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _NarrowBookCard({
    required this.book,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedBooks = ref.watch(selectedBooksProvider);
    final isSelected = selectedBooks.contains(book.id);
    final isSelecting = selectedBooks.isNotEmpty;

    return BookCard(
      book: book,
      isGridView: true,
      isSelected: isSelected,
      onTap: () {
        if (isSelecting) {
          ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
        } else {
          onTap();
        }
      },
      onLongPress: onLongPress,
    );
  }
}

/// 选择模式底部操作栏
class _BottomActionBar extends StatelessWidget {
  final int selectedCount;
  final VoidCallback onCancel;
  final VoidCallback onSelectAll;
  final VoidCallback onDelete;

  const _BottomActionBar({
    required this.selectedCount,
    required this.onCancel,
    required this.onSelectAll,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      elevation: 8,
      color: theme.colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: theme.colorScheme.outline.withOpacity(0.1)),
            ),
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: '取消',
                onPressed: onCancel,
              ),
              const SizedBox(width: 4),
              Text('已选择 $selectedCount 项', style: theme.textTheme.bodyMedium),
              const Spacer(),
              TextButton.icon(
                onPressed: onSelectAll,
                icon: const Icon(Icons.select_all, size: 18),
                label: const Text('全选'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: selectedCount > 0 ? onDelete : null,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('删除'),
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.error,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 移动书籍到分类的对话框
class _MoveBookDialog extends ConsumerStatefulWidget {
  final BookUiModel book;
  const _MoveBookDialog({required this.book});

  @override
  ConsumerState<_MoveBookDialog> createState() => _MoveBookDialogState();
}

class _MoveBookDialogState extends ConsumerState<_MoveBookDialog> {
  String? _selectedDirId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dirsAsync = ref.watch(rootDirectoriesProvider);
    return AlertDialog(
      title: const Text('移动到分类'),
      content: SizedBox(
        width: double.maxFinite,
        child: dirsAsync.when(
          loading: () => const SizedBox(
            height: 100, child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Center(child: Text('加载失败：$e')),
          data: (dirs) {
            if (dirs.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Text('暂无可用分类'),
              );
            }
            return ListView.builder(
              shrinkWrap: true,
              itemCount: dirs.length,
              itemBuilder: (context, index) {
                final dir = dirs[index];
                return RadioListTile<String>(
                  value: dir.id,
                  groupValue: _selectedDirId,
                  onChanged: (value) => setState(() => _selectedDirId = value),
                  title: Text(dir.name),
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _selectedDirId == null
              ? null
              : () async {
                  try {
                    final db = await ref.read(dbProvider.future);
                    // 找到或创建目标分类的默认书架
                    final targetDirId = _selectedDirId!;
                    final existingShelves = await db.getBookshelvesByDirectory(targetDirId);
                    String shelfId;
                    if (existingShelves.isNotEmpty) {
                      shelfId = existingShelves.first.id;
                    } else {
                      shelfId = await db.insertBookshelf(BookshelvesCompanion.insert(
                        name: '默认书架',
                        directoryId: Value(targetDirId),
                      )).then((value) => value.id);
                    }
                    // 把书加入目标书架
                    await db.addBookToBookshelf(shelfId, widget.book.id);
                    if (mounted) {
                      Navigator.of(context).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('已移动书籍')),
                      );
                    }
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('移动失败：$e')),
                      );
                    }
                  }
                },
          child: const Text('移动'),
        ),
      ],
    );
  }
}