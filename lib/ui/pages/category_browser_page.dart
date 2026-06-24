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
import '../widgets/directory_tree.dart';
import '../widgets/import_dialog.dart';

/// 当前选中的分类页面状态
/// - null: "全部" 视图
/// - 非空: 浏览该分类，content 区域显示该分类的子目录树 + 书籍
final currentCategoryProvider = StateProvider<String?>((ref) => null);

/// 分类页内"正在浏览其书籍"的子目录 ID
/// - null: 显示当前分类本身的书籍
/// - 非空: 显示该子目录的书籍
final browsingSubDirectoryProvider = StateProvider<String?>((ref) => null);

/// 分类页面：左侧子目录树 + 右侧书籍内容，响应式布局
class CategoryBrowserPage extends ConsumerWidget {
  const CategoryBrowserPage({super.key, required this.directoryId});

  final String directoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final width = MediaQuery.of(context).size.width;

    // 响应式：宽屏（>=720）双栏，窄屏单栏
    final isWide = width >= 720;

    final directoryAsync = ref.watch(directoryByIdProvider(directoryId));
    final childrenAsync = ref.watch(childDirectoriesProvider(directoryId));
    // 右栏要显示的目录：优先显示正在浏览的子目录，否则显示当前分类
    final browsingSubId = ref.watch(browsingSubDirectoryProvider);
    final rightDirId = browsingSubId ?? directoryId;
    final rightDirAsync = ref.watch(directoryByIdProvider(rightDirId));
    final booksAsync = ref.watch(directoryBooksProvider(rightDirId));
    // 显式 watch 设置 provider，确保设置变化时重建
    ref.watch(pageLayoutModeProvider);
    ref.watch(bookshelfDensityProvider);
    ref.watch(bookshelfSortOrderProvider);

    return Scaffold(
      appBar: AppBar(
        title: directoryAsync.maybeWhen(
          data: (dir) => Text(dir?.name ?? '分类'),
          orElse: () => const Text('分类'),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.more_vert),
            onPressed: () {
              directoryAsync.whenData((dir) {
                if (dir != null) _showDirectoryActions(context, ref, dir);
              });
            },
          ),
        ],
      ),
      body: directoryAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
              const SizedBox(height: 12),
              Text('加载分类失败：$e', textAlign: TextAlign.center),
            ],
          ),
        ),
        data: (dir) {
          if (dir == null) {
            return const Center(child: Text('分类不存在'));
          }
          if (isWide) {
            return _buildWideLayout(
              context, ref, dir, childrenAsync, rightDirId, rightDirAsync, booksAsync,
            );
          } else {
            return _buildNarrowLayout(
              context, ref, dir, childrenAsync, rightDirId, rightDirAsync, booksAsync,
            );
          }
        },
      ),
    );
  }

  // ============================================================
  // 宽屏布局：左侧目录树（固定宽度 280），右侧书籍
  // ============================================================

  Widget _buildWideLayout(
    BuildContext context,
    WidgetRef ref,
    Directory currentDir,
    AsyncValue<List<Directory>> childrenAsync,
    String rightDirId,
    AsyncValue<Directory?> rightDirAsync,
    AsyncValue<List<BookUiModel>> booksAsync,
  ) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 左侧：子目录树（始终显示当前分类的子目录，递归展示次级目录）
        Container(
          width: 280,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(
              right: BorderSide(
                color: theme.colorScheme.outline.withOpacity(0.1),
                width: 1,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildLeftHeader(context, ref, theme, currentDir),
              Expanded(
                child: _buildLeftTree(context, ref, theme, currentDir, childrenAsync),
              ),
            ],
          ),
        ),
        // 视觉分隔
        VerticalDivider(width: 1, thickness: 1, color: theme.colorScheme.outline.withOpacity(0.1)),
        // 右侧：书籍内容
        Expanded(
          child: _buildRightContent(
            context, ref, theme, currentDir, rightDirId, rightDirAsync, booksAsync,
          ),
        ),
      ],
    );
  }

  Widget _buildLeftHeader(BuildContext context, WidgetRef ref, ThemeData theme, Directory currentDir) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outline.withOpacity(0.08)),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.account_tree_outlined, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Text('子目录', style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.primary,
          )),
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.add, size: 20),
            tooltip: '新建子目录',
            onPressed: () => _showCreateChildDirectoryDialog(context, ref, currentDir),
          ),
        ],
      ),
    );
  }

  Widget _buildLeftTree(
    BuildContext context, WidgetRef ref, ThemeData theme,
    Directory currentDir, AsyncValue<List<Directory>> childrenAsync,
  ) {
    return childrenAsync.when(
      loading: () => const Center(child: SizedBox(
        height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2),
      )),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('加载失败：$e', style: TextStyle(color: theme.colorScheme.error)),
        ),
      ),
      data: (children) {
        if (children.isEmpty) {
          return _buildEmptyChildrenState(context, ref, theme, currentDir);
        }
        final browsingSubId = ref.watch(browsingSubDirectoryProvider);
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            for (final child in children)
              DirectoryTreeItem(
                directory: child,
                depth: 0,
                isBrowsing: browsingSubId == child.id,
                onTap: () {
                  // 点击子目录：右栏刷新显示该子目录的书籍
                  ref.read(browsingSubDirectoryProvider.notifier).state = child.id;
                },
                onLongPress: () => _showDirectoryActions(context, ref, child),
              ),
          ],
        );
      },
    );
  }

  Widget _buildEmptyChildrenState(BuildContext context, WidgetRef ref, ThemeData theme, Directory currentDir) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.folder_outlined, size: 36, color: theme.colorScheme.onSurface.withOpacity(0.2)),
            const SizedBox(height: 8),
            Text('暂无子目录',
                style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withOpacity(0.4))),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _showCreateChildDirectoryDialog(context, ref, currentDir),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('新建子目录'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRightContent(
    BuildContext context, WidgetRef ref, ThemeData theme,
    Directory currentDir, String rightDirId, AsyncValue<Directory?> rightDirAsync,
    AsyncValue<List<BookUiModel>> booksAsync,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildRightHeader(context, ref, theme, currentDir, rightDirId, rightDirAsync, booksAsync),
        Expanded(child: _buildBooksContent(context, ref, theme, rightDirId, rightDirAsync, booksAsync)),
      ],
    );
  }

  Widget _buildRightHeader(
    BuildContext context, WidgetRef ref, ThemeData theme,
    Directory currentDir, String rightDirId, AsyncValue<Directory?> rightDirAsync,
    AsyncValue<List<BookUiModel>> booksAsync,
  ) {
    final bookCount = booksAsync.valueOrNull?.length ?? 0;
    final isBrowsingSub = rightDirId != currentDir.id;
    final displayedDirName = isBrowsingSub
        ? (rightDirAsync.valueOrNull?.name ?? '')
        : currentDir.name;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outline.withOpacity(0.08)),
        ),
      ),
      child: Row(
        children: [
          // 浏览子目录时显示"返回上级"
          if (isBrowsingSub) ...[
            IconButton(
              icon: const Icon(Icons.arrow_back, size: 20),
              tooltip: '返回上级',
              onPressed: () {
                ref.read(browsingSubDirectoryProvider.notifier).state = null;
              },
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
            const SizedBox(width: 4),
          ],
          Icon(Icons.menu_book_outlined, size: 18, color: theme.colorScheme.secondary),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              isBrowsingSub ? '$displayedDirName · 书籍' : '书籍',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.secondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text('$bookCount',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.secondary,
                  fontWeight: FontWeight.w600,
                )),
          ),
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.file_upload_outlined),
            tooltip: '导入到该分类',
            onPressed: () => _showImportDialog(context, currentDir),
          ),
        ],
      ),
    );
  }

  Widget _buildBooksContent(
    BuildContext context, WidgetRef ref, ThemeData theme,
    String rightDirId, AsyncValue<Directory?> rightDirAsync,
    AsyncValue<List<BookUiModel>> booksAsync,
  ) {
    return booksAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
            const SizedBox(height: 12),
            Text('加载书籍失败：$e', textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                // StreamProvider 没有 invalidate，这里只是触发依赖重读
                ref.invalidate(directoryBooksProvider);
              },
              child: const Text('重试'),
            ),
          ],
        ),
      ),
      data: (books) {
        if (books.isEmpty) {
          final rightDir = rightDirAsync.valueOrNull;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.library_books_outlined, size: 48,
                      color: theme.colorScheme.onSurface.withOpacity(0.2)),
                  const SizedBox(height: 12),
                  Text(
                    rightDir == null ? '加载中...' : '《${rightDir.name}》下暂无书籍',
                    style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurface.withOpacity(0.5)),
                  ),
                ],
              ),
            ),
          );
        }
        return _CategoryBookGrid(
          books: books,
          directoryId: rightDirId,
        );
      },
    );
  }

  // ============================================================
  // 窄屏布局：上方子目录树（可折叠），下方书籍
  // ============================================================

  Widget _buildNarrowLayout(
    BuildContext context,
    WidgetRef ref,
    Directory currentDir,
    AsyncValue<List<Directory>> childrenAsync,
    String rightDirId,
    AsyncValue<Directory?> rightDirAsync,
    AsyncValue<List<BookUiModel>> booksAsync,
  ) {
    final isGrid = ref.watch(pageLayoutModeProvider);
    final density = ref.watch(bookshelfDensityProvider);
    final sortDesc = ref.watch(bookshelfSortOrderProvider);

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: _buildNarrowSubdirsSection(context, ref, currentDir, childrenAsync),
        ),
        SliverToBoxAdapter(
          child: _buildNarrowBooksHeader(
            context, ref, currentDir, rightDirId, rightDirAsync, booksAsync,
          ),
        ),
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
                      '《${rightDirAsync.valueOrNull?.name ?? currentDir.name}》下暂无书籍',
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ),
                ),
              );
            }
            final sorted = List<BookUiModel>.from(books)
              ..sort((a, b) => sortDesc
                  ? b.title.compareTo(a.title)
                  : a.title.compareTo(b.title));
            if (isGrid) {
              final width = MediaQuery.of(context).size.width;
              final columns = _narrowColumns(width, density);
              final aspect = _narrowAspect(density, columns);
              return SliverPadding(
                padding: const EdgeInsets.all(12),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    childAspectRatio: aspect,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _buildBookCard(context, ref, sorted[index]),
                    childCount: sorted.length,
                  ),
                ),
              );
            } else {
              return SliverPadding(
                padding: const EdgeInsets.all(12),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _buildBookCard(context, ref, sorted[index]),
                    childCount: sorted.length,
                  ),
                ),
              );
            }
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 80)),
      ],
    );
  }

  /// 窄屏网格列数计算（全宽）
  int _narrowColumns(double width, BookshelfDensity density) {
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

  /// 窄屏网格子项宽高比
  double _narrowAspect(BookshelfDensity density, int columns) {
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

  Widget _buildNarrowSubdirsSection(
    BuildContext context, WidgetRef ref,
    Directory currentDir, AsyncValue<List<Directory>> childrenAsync,
  ) {
    return childrenAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (children) {
        if (children.isEmpty) return const SizedBox.shrink();
        final browsingSubId = ref.watch(browsingSubDirectoryProvider);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
              child: Row(
                children: [
                  const Icon(Icons.account_tree_outlined, size: 16),
                  const SizedBox(width: 6),
                  Text('子目录 (${children.length})',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.add, size: 20),
                    tooltip: '新建子目录',
                    onPressed: () => _showCreateChildDirectoryDialog(context, ref, currentDir),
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
                  // 点击子目录：右栏切换为该子目录的书籍
                  ref.read(browsingSubDirectoryProvider.notifier).state = child.id;
                },
                onLongPress: () => _showDirectoryActions(context, ref, child),
              ),
            const Divider(height: 16, thickness: 0.5),
          ],
        );
      },
    );
  }

  Widget _buildNarrowBooksHeader(
    BuildContext context, WidgetRef ref,
    Directory currentDir, String rightDirId, AsyncValue<Directory?> rightDirAsync,
    AsyncValue<List<BookUiModel>> booksAsync,
  ) {
    final bookCount = booksAsync.valueOrNull?.length ?? 0;
    final isBrowsingSub = rightDirId != currentDir.id;
    final dirName = isBrowsingSub
        ? (rightDirAsync.valueOrNull?.name ?? '')
        : currentDir.name;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          if (isBrowsingSub) ...[
            IconButton(
              icon: const Icon(Icons.arrow_back, size: 20),
              tooltip: '返回上级',
              onPressed: () => ref.read(browsingSubDirectoryProvider.notifier).state = null,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
            const SizedBox(width: 4),
          ],
          const Icon(Icons.menu_book_outlined, size: 16),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              isBrowsingSub ? '$dirName · 书籍 ($bookCount)' : '书籍 ($bookCount)',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.file_upload_outlined, size: 20),
            tooltip: '导入到该分类',
            onPressed: () => _showImportDialog(context, currentDir),
          ),
          IconButton(
            icon: Icon(
              ref.watch(pageLayoutModeProvider) ? Icons.view_list : Icons.grid_view,
              size: 20,
            ),
            tooltip: ref.watch(pageLayoutModeProvider) ? '切换为列表' : '切换为封面',
            onPressed: () => ref.read(pageLayoutModeProvider.notifier).toggle(),
          ),
        ],
      ),
    );
  }

  Widget _buildBookCard(BuildContext context, WidgetRef ref, BookUiModel book) {
    final isGrid = ref.watch(pageLayoutModeProvider);
    return BookCard(
      book: book,
      isGridView: isGrid,
      isSelected: false,
      onTap: () {
        context.push('/reader/${book.id}');
      },
      onLongPress: () {
        ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
      },
    );
  }

  // ============================================================
  // 操作 Dialogs
  // ============================================================

  void _showDirectoryActions(BuildContext context, WidgetRef ref, Directory dir) {
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(dir.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        children: [
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => CategoryBrowserPage(directoryId: dir.id),
                ),
              );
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
              _showRenameDirectoryDialog(context, ref, dir);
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
              _confirmDeleteDirectory(context, ref, dir);
            },
            child: ListTile(
              leading: Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('删除', style: TextStyle(color: Colors.red)),
              subtitle: const Text('将删除子目录、书架及关联'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }

  void _showRenameDirectoryDialog(BuildContext context, WidgetRef ref, Directory dir) {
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
          onSubmitted: (value) => _performRename(ctx, ref, dir, controller),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () => _performRename(ctx, ref, dir, controller),
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  Future<void> _performRename(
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
      ref.invalidate(rootDirectoriesProvider);
      ref.invalidate(childDirectoriesProvider);
      ref.invalidate(directoryByIdProvider(dir.id));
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
          onSubmitted: (value) => _performCreate(ctx, ref, parent, controller),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () => _performCreate(ctx, ref, parent, controller),
            child: const Text('创建'),
          ),
        ],
      ),
    );
  }

  Future<void> _performCreate(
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
      ref.invalidate(rootDirectoriesProvider);
      ref.invalidate(childDirectoriesProvider(parent.id));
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

  void _confirmDeleteDirectory(BuildContext context, WidgetRef ref, Directory dir) {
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
                if (ref.read(currentCategoryProvider) == dir.id) {
                  ref.read(currentCategoryProvider.notifier).state = null;
                }
                ref.invalidate(rootDirectoriesProvider);
                ref.invalidate(childDirectoriesProvider);
                ref.invalidate(allBooksProvider);
                ref.invalidate(unclassifiedBooksProvider);
                ref.invalidate(classifiedBookIdsProvider);
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('已删除分类"${dir.name}"')),
                  );
                  // 如果当前页面就是这个被删除的分类，返回上一页
                  if (directoryId == dir.id && Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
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

  void _showImportDialog(BuildContext context, Directory dir) {
    showDialog(
      context: context,
      builder: (_) => ImportDialog(targetDirectoryId: dir.id),
    );
  }
}

/// 分类页面内的书籍网格
class _CategoryBookGrid extends ConsumerWidget {
  final List<BookUiModel> books;
  final String directoryId;

  const _CategoryBookGrid({required this.books, required this.directoryId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isGrid = ref.watch(pageLayoutModeProvider);
    final density = ref.watch(bookshelfDensityProvider);
    final groupMode = ref.watch(bookshelfGroupProvider);
    final sortDesc = ref.watch(bookshelfSortOrderProvider);
    final selectedBooks = ref.watch(selectedBooksProvider);
    final isSelecting = selectedBooks.isNotEmpty;

    final width = MediaQuery.of(context).size.width;
    final columns = _calcColumns(width, density, isSelecting);
    final aspect = _calcAspect(density, columns);

    if (groupMode == BookshelfGroupMode.none) {
      final sorted = List<BookUiModel>.from(books)
        ..sort((a, b) => sortDesc
            ? b.title.compareTo(a.title)
            : a.title.compareTo(b.title));
      return _buildGridStack(
        context, ref, sorted, columns, aspect, isGrid, density,
        selectedBooks, isSelecting,
      );
    }

    // 分组模式：按 groupMode 拆分为多个分组分别渲染
    final groups = _groupBooks(books, groupMode, sortDesc);
    final entries = groups.entries.toList();
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 80),
      itemCount: entries.length,
      itemBuilder: (context, groupIndex) {
        final entry = entries[groupIndex];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Text(
                    entry.key,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${entry.value.length}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withOpacity(0.4),
                        ),
                  ),
                ],
              ),
            ),
            _buildGridStack(
              context, ref, entry.value, columns, aspect, isGrid, density,
              selectedBooks, isSelecting, shrinkWrap: true,
            ),
          ],
        );
      },
    );
  }

  Widget _buildGridStack(
    BuildContext context,
    WidgetRef ref,
    List<BookUiModel> list,
    int columns,
    double aspect,
    bool isGrid,
    BookshelfDensity density,
    Set<String> selectedBooks,
    bool isSelecting, {
    bool shrinkWrap = false,
  }) {
    return Stack(
      children: [
        isGrid
            ? GridView.builder(
                shrinkWrap: shrinkWrap,
                physics: shrinkWrap
                    ? const NeverScrollableScrollPhysics()
                    : const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16, 0, 16, isSelecting ? 80 : 16),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  childAspectRatio: aspect,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final book = list[index];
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
                    onLongPress: () {
                      if (!isSelecting) {
                        ref.read(selectedBooksProvider.notifier).clearSelection();
                      }
                      ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
                    },
                  );
                },
              )
            : ListView.builder(
                shrinkWrap: shrinkWrap,
                physics: shrinkWrap
                    ? const NeverScrollableScrollPhysics()
                    : const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16, 0, 16, isSelecting ? 80 : 16),
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final book = list[index];
                  return BookCard(
                    book: book,
                    isGridView: false,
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
                      if (!isSelecting) {
                        ref.read(selectedBooksProvider.notifier).clearSelection();
                      }
                      ref.read(selectedBooksProvider.notifier).toggleSelection(book.id);
                    },
                  );
                },
              ),
        if (isSelecting)
          Positioned(
            left: 0, right: 0, bottom: 0,
            child: _CategorySelectionBar(
              selectedCount: selectedBooks.length,
              onDelete: () => _confirmDeleteSelected(context, ref, selectedBooks),
              onSelectAll: () {
                if (selectedBooks.length == list.length) {
                  ref.read(selectedBooksProvider.notifier).clearSelection();
                } else {
                  for (final b in list) {
                    if (!selectedBooks.contains(b.id)) {
                      ref.read(selectedBooksProvider.notifier).toggleSelection(b.id);
                    }
                  }
                }
              },
              onCancel: () => ref.read(selectedBooksProvider.notifier).clearSelection(),
            ),
          ),
      ],
    );
  }

  /// 按分组模式分组并按 sortDesc 排好序
  Map<String, List<BookUiModel>> _groupBooks(
    List<BookUiModel> source,
    BookshelfGroupMode mode,
    bool sortDesc,
  ) {
    int cmp(BookUiModel a, BookUiModel b) =>
        sortDesc ? -a.title.compareTo(b.title) : a.title.compareTo(b.title);

    switch (mode) {
      case BookshelfGroupMode.byFormat:
        final grouped = <String, List<BookUiModel>>{};
        for (final book in source) {
          grouped.putIfAbsent(book.formatDisplayName, () => []).add(book);
        }
        for (final list in grouped.values) {
          list.sort(cmp);
        }
        final keys = grouped.keys.toList()..sort();
        return {for (final k in keys) k: grouped[k]!};

      case BookshelfGroupMode.byImportTime:
        final now = DateTime.now();
        final today = <BookUiModel>[];
        final thisWeek = <BookUiModel>[];
        final earlier = <BookUiModel>[];
        for (final book in source) {
          final diff = now.difference(book.addedAt);
          if (diff.inDays < 1) {
            today.add(book);
          } else if (diff.inDays < 7) {
            thisWeek.add(book);
          } else {
            earlier.add(book);
          }
        }
        for (final list in [today, thisWeek, earlier]) {
          list.sort(cmp);
        }
        return {
          if (today.isNotEmpty) '今天': today,
          if (thisWeek.isNotEmpty) '本周': thisWeek,
          if (earlier.isNotEmpty) '更早': earlier,
        };

      case BookshelfGroupMode.none:
        return {'全部': source};
    }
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

  int _calcColumns(double width, BookshelfDensity density, bool isSelecting) {
    if (isSelecting) {
      // 选择模式下右侧栏变窄
      final effectiveWidth = width - 281; // 280 left + 1 divider
      if (effectiveWidth < 360) return 3;
      if (effectiveWidth < 600) return 4;
      if (effectiveWidth < 900) return 5;
      return 6;
    }
    final effectiveWidth = width - 281;
    switch (density) {
      case BookshelfDensity.compact:
        if (effectiveWidth < 400) return 4;
        if (effectiveWidth < 700) return 6;
        return 8;
      case BookshelfDensity.comfortable:
        if (effectiveWidth < 400) return 3;
        if (effectiveWidth < 700) return 5;
        return 7;
      case BookshelfDensity.coverOnly:
        if (effectiveWidth < 400) return 3;
        if (effectiveWidth < 700) return 4;
        return 6;
      case BookshelfDensity.adaptive:
        if (effectiveWidth < 400) return 3;
        if (effectiveWidth < 700) return 5;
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

/// 分类页面选择模式底部操作栏
class _CategorySelectionBar extends StatelessWidget {
  final int selectedCount;
  final VoidCallback onDelete;
  final VoidCallback onSelectAll;
  final VoidCallback onCancel;

  const _CategorySelectionBar({
    required this.selectedCount,
    required this.onDelete,
    required this.onSelectAll,
    required this.onCancel,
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