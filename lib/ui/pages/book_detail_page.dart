import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/database.dart'
    show TagsCompanion, Highlight, Bookmark, AppDatabase;
import '../../models/book.dart';
import '../../state/library_state.dart';
import '../widgets/reading_progress.dart';

enum BookmarkSortMode { page, timeDesc, chapter }

final _bookmarkSortModeProvider = StateProvider<BookmarkSortMode>(
  (ref) => BookmarkSortMode.page,
);

const List<(String, Color)> _highlightColors = [
  ('#FFEB3B', Color(0xFFFFEB3B)),
  ('#66BB6A', Color(0xFF66BB6A)),
  ('#42A5F5', Color(0xFF42A5F5)),
  ('#EF5350', Color(0xFFEF5350)),
  ('#FFA726', Color(0xFFFFA726)),
  ('#AB47BC', Color(0xFFAB47BC)),
];

class BookDetailPage extends ConsumerWidget {
  final BookUiModel book;

  const BookDetailPage({super.key, required this.book});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          _buildAppBar(context, theme, ref),
          SliverToBoxAdapter(child: _buildBookInfo(context, theme)),
          SliverToBoxAdapter(child: _buildProgressSection(context, theme)),
          SliverToBoxAdapter(child: _buildActions(context, theme, ref)),
          SliverToBoxAdapter(
            child: _buildBookmarksSection(context, theme, ref),
          ),
          SliverToBoxAdapter(
            child: _buildHighlightsSection(context, theme, ref),
          ),
          SliverToBoxAdapter(child: _buildMetaEditSection(context, theme, ref)),
          const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
        ],
      ),
    );
  }

  Widget _buildAppBar(BuildContext context, ThemeData theme, WidgetRef ref) {
    return SliverAppBar(
      expandedHeight: 280,
      pinned: true,
      actions: [
        IconButton(
          icon: Icon(
            book.isFavorite ? Icons.favorite : Icons.favorite_border,
            color: book.isFavorite ? Colors.red : null,
          ),
          onPressed: () async {
            final db = ref.read(dbProvider).valueOrNull;
            if (db != null) {
              await db.toggleFavorite(book.id);
              ref.invalidate(allBooksProvider);
              ref.invalidate(favoriteBooksProvider);
              ref.invalidate(bookByIdProvider(book.id));
            }
          },
          tooltip: book.isFavorite ? '取消收藏' : '添加收藏',
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                theme.colorScheme.primary.withValues(alpha: 0.2),
                theme.colorScheme.surface,
              ],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: Container(
                width: 140,
                height: 196,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: _buildCoverImage(theme),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCoverImage(ThemeData theme) {
    if (book.coverPath != null && book.coverPath!.isNotEmpty) {
      return Image.file(
        File(book.coverPath!),
        fit: BoxFit.cover,
        cacheWidth: 480,
        errorBuilder: (_, __, ___) => _buildCoverPlaceholder(theme),
      );
    }
    return _buildCoverPlaceholder(theme);
  }

  Widget _buildCoverPlaceholder(ThemeData theme) {
    return Container(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.book,
          size: 48,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
        ),
      ),
    );
  }

  Widget _buildBookInfo(BuildContext context, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          Text(
            book.title,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            book.author,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _InfoChip(
                icon: Icons.insert_drive_file,
                label: book.formatDisplayName,
              ),
              const SizedBox(width: 12),
              _InfoChip(icon: Icons.storage, label: book.fileSizeDisplay),
              if (book.pageCount != null) ...[
                const SizedBox(width: 12),
                _InfoChip(
                  icon: Icons.auto_stories,
                  label: '${book.pageCount} 页',
                ),
              ],
            ],
          ),
          if (book.description != null && book.description!.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              book.description!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.5,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProgressSection(BuildContext context, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ReadingProgress(
        progress: book.readingProgress,
        currentPage: book.currentPage > 0 ? book.currentPage : 1,
        totalPages: book.pageCount ?? 100,
        lastReadAt: book.lastReadAt,
      ),
    );
  }

  Widget _buildActions(BuildContext context, ThemeData theme, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: () {
                context.push('/reader/${book.id}');
              },
              icon: const Icon(Icons.play_arrow),
              label: Text(book.readingProgress > 0 ? '继续阅读' : '开始阅读'),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    _showDirectoryPicker(context, ref);
                  },
                  icon: const Icon(Icons.bookmark_add),
                  label: const Text('添加到目录'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    _showTagDialog(context, ref);
                  },
                  icon: const Icon(Icons.label),
                  label: const Text('添加标签'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder:
                        (context) => AlertDialog(
                          title: const Text('删除书籍'),
                          content: Text('确定要删除"${book.title}"吗？'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text('取消'),
                            ),
                            FilledButton(
                              onPressed: () async {
                                final db = ref.read(dbProvider).valueOrNull;
                                if (db != null) {
                                  await db.deleteBook(book.id);
                                }
                                ref.invalidate(allBooksProvider);
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                  Navigator.of(context).pop();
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
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                child: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBookmarksSection(
    BuildContext context,
    ThemeData theme,
    WidgetRef ref,
  ) {
    final bookmarksAsync = ref.watch(bookmarksProvider(book.id));
    final sortMode = ref.watch(_bookmarkSortModeProvider);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bookmarks, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                '书签',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              PopupMenuButton<BookmarkSortMode>(
                icon: const Icon(Icons.sort, size: 18),
                tooltip: '排序',
                onSelected:
                    (mode) =>
                        ref.read(_bookmarkSortModeProvider.notifier).state =
                            mode,
                itemBuilder:
                    (context) => [
                      const PopupMenuItem(
                        value: BookmarkSortMode.page,
                        child: Text('按页码'),
                      ),
                      const PopupMenuItem(
                        value: BookmarkSortMode.timeDesc,
                        child: Text('按时间（最新优先）'),
                      ),
                      const PopupMenuItem(
                        value: BookmarkSortMode.chapter,
                        child: Text('按章节'),
                      ),
                    ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          bookmarksAsync.when(
            data:
                (bookmarks) =>
                    bookmarks.isEmpty
                        ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Text(
                              '暂无书签',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurface.withValues(alpha: 
                                  0.4,
                                ),
                              ),
                            ),
                          ),
                        )
                        : Column(
                          children:
                              _sortBookmarks(bookmarks, sortMode)
                                  .map(
                                    (b) => ListTile(
                                      dense: true,
                                      leading: const Icon(
                                        Icons.bookmark,
                                        size: 20,
                                      ),
                                      title: Text(
                                        b.chapterTitle ?? '书签',
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                      subtitle:
                                          b.pageNumber != null
                                              ? Text(
                                                '第 ${b.pageNumber} 页',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                ),
                                              )
                                              : null,
                                      trailing: IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 16,
                                        ),
                                        onPressed: () async {
                                          final db =
                                              ref.read(dbProvider).valueOrNull;
                                          if (db != null) {
                                            await db.deleteBookmark(b.id);
                                            ref.invalidate(
                                              bookmarksProvider(book.id),
                                            );
                                          }
                                        },
                                      ),
                                      onTap: () {
                                        context.push(
                                          '/reader/${book.id}?position=${b.position}',
                                        );
                                      },
                                      onLongPress:
                                          () => _showBookmarkEditDialog(
                                            context,
                                            ref,
                                            b,
                                          ),
                                    ),
                                  )
                                  .toList(),
                        ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildHighlightsSection(
    BuildContext context,
    ThemeData theme,
    WidgetRef ref,
  ) {
    final highlightsAsync = ref.watch(highlightsProvider(book.id));

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.highlight, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                '高亮与笔记',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              highlightsAsync.maybeWhen(
                data:
                    (highlights) =>
                        highlights.isEmpty
                            ? const SizedBox.shrink()
                            : IconButton(
                              icon: const Icon(Icons.file_download, size: 18),
                              tooltip: '导出',
                              onPressed:
                                  () => _exportHighlightsToMarkdown(
                                    book,
                                    highlights,
                                  ),
                            ),
                orElse: () => const SizedBox.shrink(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          highlightsAsync.when(
            data:
                (highlights) =>
                    highlights.isEmpty
                        ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Text(
                              '暂无高亮',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurface.withValues(alpha: 
                                  0.4,
                                ),
                              ),
                            ),
                          ),
                        )
                        : Builder(
                          builder: (context) {
                            final groups = <String?, List<Highlight>>{};
                            for (final h in highlights) {
                              groups
                                  .putIfAbsent(h.chapterTitle, () => [])
                                  .add(h);
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children:
                                  groups.entries.expand((entry) {
                                    return <Widget>[
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          top: 8,
                                          bottom: 6,
                                        ),
                                        child: Text(
                                          '${entry.key ?? '未知章节'} · ${entry.value.length}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: theme.colorScheme.onSurface
                                                .withValues(alpha: 0.5),
                                          ),
                                        ),
                                      ),
                                      ...entry.value.map(
                                        (h) => InkWell(
                                          onTap:
                                              () => _showHighlightEditDialog(
                                                context,
                                                ref,
                                                h,
                                              ),
                                          onLongPress:
                                              () => context.push(
                                                '/reader/${book.id}?position=${h.startPosition}',
                                              ),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          child: Container(
                                            margin: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(
                                              color: theme
                                                  .colorScheme
                                                  .surfaceContainerHighest
                                                  .withValues(alpha: 0.5),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border(
                                                left: BorderSide(
                                                  color: _parseColor(h.color),
                                                  width: 3,
                                                ),
                                              ),
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '"${h.textContent}"',
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontStyle: FontStyle.italic,
                                                  ),
                                                  maxLines: 3,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                if (h.note != null &&
                                                    h.note!.isNotEmpty) ...[
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    '笔记: ${h.note}',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: theme
                                                          .colorScheme
                                                          .onSurface
                                                          .withValues(alpha: 0.6),
                                                    ),
                                                  ),
                                                ],
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.end,
                                                  children: [
                                                    if (h.pageNumber != null)
                                                      Text(
                                                        '第 ${h.pageNumber} 页',
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          color: theme
                                                              .colorScheme
                                                              .onSurface
                                                              .withValues(alpha: 0.4),
                                                        ),
                                                      ),
                                                    const SizedBox(width: 8),
                                                    IconButton(
                                                      icon: const Icon(
                                                        Icons.delete_outline,
                                                        size: 16,
                                                      ),
                                                      onPressed: () async {
                                                        final db =
                                                            ref
                                                                .read(
                                                                  dbProvider,
                                                                )
                                                                .valueOrNull;
                                                        if (db != null) {
                                                          await db
                                                              .deleteHighlight(
                                                                h.id,
                                                              );
                                                          ref.invalidate(
                                                            highlightsProvider(
                                                              book.id,
                                                            ),
                                                          );
                                                        }
                                                      },
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ];
                                  }).toList(),
                            );
                          },
                        ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildMetaEditSection(
    BuildContext context,
    ThemeData theme,
    WidgetRef ref,
  ) {
    final titleController = TextEditingController(text: book.title);
    final authorController = TextEditingController(text: book.author);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.edit, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                '元数据',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: titleController,
            decoration: const InputDecoration(
              labelText: '标题',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: authorController,
            decoration: const InputDecoration(
              labelText: '作者',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: () async {
                final db = ref.read(dbProvider).valueOrNull;
                if (db != null) {
                  await db.updateBookMetadata(
                    book.id,
                    title: titleController.text,
                    author: authorController.text,
                  );
                  ref.invalidate(allBooksProvider);
                  ref.invalidate(bookByIdProvider(book.id));
                  if (context.mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(const SnackBar(content: Text('元数据已保存')));
                  }
                }
              },
              child: const Text('保存修改'),
            ),
          ),
        ],
      ),
    );
  }

  void _showDirectoryPicker(BuildContext context, WidgetRef ref) {
    final dirsAsync = ref.read(rootDirectoriesProvider);

    dirsAsync.whenData((directories) {
      showDialog(
        context: context,
        builder:
            (context) => AlertDialog(
              title: const Text('选择目录'),
              content:
                  directories.isEmpty
                      ? const Text('暂无目录，请先创建目录')
                      : SizedBox(
                        width: double.maxFinite,
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: directories.length,
                          itemBuilder: (context, index) {
                            final dir = directories[index];
                            return ListTile(
                              leading: const Icon(Icons.folder),
                              title: Text(dir.name),
                              onTap: () async {
                                final db = ref.read(dbProvider).valueOrNull;
                                if (db != null) {
                                  await db.addBookToDirectory(dir.id, book.id);
                                }
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('已添加到"${dir.name}"'),
                                    ),
                                  );
                                }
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
              ],
            ),
      );
    });
  }

  void _showTagDialog(BuildContext context, WidgetRef ref) {
    final tagController = TextEditingController();
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('添加标签'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: tagController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: '输入标签名称...',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _addTag(context, ref, tagController.text),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => _addTag(context, ref, tagController.text),
                child: const Text('添加'),
              ),
            ],
          ),
    );
  }

  void _addTag(BuildContext context, WidgetRef ref, String tagName) async {
    if (tagName.trim().isEmpty) return;
    // 首次读取时数据库可能仍在异步打开，必须等待 future 而不是取 valueOrNull。
    final AppDatabase db;
    try {
      db = await ref.read(dbProvider.future);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('添加标签失败: $e')));
      }
      return;
    }

    try {
      final tag =
          await db.getTagByName(tagName.trim()) ??
          await db.insertTagReturning(
            TagsCompanion(name: Value(tagName.trim())),
          );
      await db.addTagToBook(tag.id, book.id);
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('标签"$tagName"已添加')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('添加标签失败: $e')));
      }
    }
  }

  List<Bookmark> _sortBookmarks(
    List<Bookmark> bookmarks,
    BookmarkSortMode mode,
  ) {
    final list = List<Bookmark>.from(bookmarks);
    switch (mode) {
      case BookmarkSortMode.page:
        list.sort((a, b) => a.position.compareTo(b.position));
        break;
      case BookmarkSortMode.timeDesc:
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
      case BookmarkSortMode.chapter:
        list.sort(
          (a, b) => (a.chapterTitle ?? '').compareTo(b.chapterTitle ?? ''),
        );
        break;
    }
    return list;
  }

  void _showHighlightEditDialog(
    BuildContext context,
    WidgetRef ref,
    Highlight h,
  ) {
    final textController = TextEditingController(text: h.textContent);
    final noteController = TextEditingController(text: h.note ?? '');
    String selectedColor = h.color;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder:
              (context, setState) => AlertDialog(
                title: const Text('编辑高亮'),
                content: SizedBox(
                  width: double.maxFinite,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: textController,
                          maxLines: null,
                          decoration: const InputDecoration(
                            labelText: '文本内容',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: noteController,
                          maxLines: null,
                          decoration: const InputDecoration(
                            labelText: '笔记',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text('颜色'),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children:
                              _highlightColors.map((c) {
                                final selected = c.$1 == selectedColor;
                                return GestureDetector(
                                  onTap:
                                      () =>
                                          setState(() => selectedColor = c.$1),
                                  child: Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: c.$2,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color:
                                            selected
                                                ? Theme.of(
                                                  context,
                                                ).colorScheme.onSurface
                                                : Colors.white,
                                        width: selected ? 3 : 2,
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    onPressed: () async {
                      final db = ref.read(dbProvider).valueOrNull;
                      if (db != null) {
                        await db.updateHighlight(
                          h.id,
                          textContent: textController.text,
                          note: noteController.text,
                          color: selectedColor,
                        );
                        ref.invalidate(highlightsProvider(book.id));
                      }
                      if (context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
                    child: const Text('保存'),
                  ),
                ],
              ),
        );
      },
    );
  }

  void _showBookmarkEditDialog(
    BuildContext context,
    WidgetRef ref,
    Bookmark b,
  ) {
    final noteController = TextEditingController(text: b.note ?? '');

    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('编辑书签'),
            content: TextField(
              controller: noteController,
              maxLines: null,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '笔记',
                border: OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () async {
                  final db = ref.read(dbProvider).valueOrNull;
                  if (db != null) {
                    await db.updateBookmark(b.id, note: noteController.text);
                    ref.invalidate(bookmarksProvider(book.id));
                  }
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
                child: const Text('保存'),
              ),
            ],
          ),
    );
  }

  Future<void> _exportHighlightsToMarkdown(
    BookUiModel book,
    List<Highlight> highlights,
  ) async {
    final buffer = StringBuffer();
    buffer.writeln('# 《${book.title}》笔记');
    buffer.writeln();

    final groups = <String?, List<Highlight>>{};
    for (final h in highlights) {
      groups.putIfAbsent(h.chapterTitle, () => []).add(h);
    }

    groups.forEach((chapter, items) {
      for (final h in items) {
        buffer.writeln('## ${chapter ?? '未知章节'}（第${h.pageNumber ?? 0}页）');
        buffer.writeln();
        buffer.writeln('> ${h.textContent}');
        buffer.writeln();
        if (h.note != null && h.note!.isNotEmpty) {
          buffer.writeln('笔记: ${h.note}');
          buffer.writeln();
        }
        buffer.writeln('---');
        buffer.writeln();
      }
    });

    final markdown = buffer.toString();
    final now = DateTime.now();
    final fileName =
        '${book.title}_笔记_${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}.md';

    await FilePicker.saveFile(
      dialogTitle: '导出笔记',
      fileName: fileName,
      bytes: utf8.encode(markdown),
    );
  }

  Color _parseColor(String? colorStr) {
    if (colorStr == null) return const Color(0xFFFFEB3B);
    try {
      final hex = colorStr.replaceFirst('#', '');
      return Color(int.parse('FF$hex', radix: 16));
    } catch (_) {
      return const Color(0xFFFFEB3B);
    }
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _InfoChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: theme.colorScheme.surfaceContainerHighest,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}
