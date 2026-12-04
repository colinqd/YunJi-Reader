import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/book.dart' show BookFormat;
import '../../state/settings_state.dart';

class BookshelfSettingsSheet extends ConsumerWidget {
  const BookshelfSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isGrid = ref.watch(pageLayoutModeProvider);
    final groupMode = ref.watch(bookshelfGroupProvider);
    final sortDesc = ref.watch(bookshelfSortOrderProvider);
    final sortField = ref.watch(bookshelfSortFieldProvider);
    final filterFormat = ref.watch(bookshelfFilterFormatProvider);
    final filterReadingStatus = ref.watch(bookshelfFilterReadingStatusProvider);

    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).padding.bottom + 16,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SingleChildScrollView(
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 拖拽条
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // 标题
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Text(
              '书架设置',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),

          const SizedBox(height: 8),

          // ==========================================
          // 布局模式（原布局密度入口，整合网格/列表切换）
          // ==========================================
          const _SectionTitle(title: '布局模式'),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: true,
                  label: Text('网格'),
                  icon: Icon(Icons.grid_view, size: 18),
                ),
                ButtonSegment(
                  value: false,
                  label: Text('列表'),
                  icon: Icon(Icons.view_list, size: 18),
                ),
              ],
              selected: {isGrid},
              onSelectionChanged: (selected) {
                ref.read(pageLayoutModeProvider.notifier).set(selected.first);
              },
            ),
          ),

          const SizedBox(height: 16),

          // ==========================================
          // 排序方式
          // ==========================================
          const _SectionTitle(title: '排序方式'),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const Icon(Icons.sort, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButton<BookshelfSortField>(
                    value: sortField,
                    isExpanded: true,
                    underline: const SizedBox(),
                    style: theme.textTheme.bodyMedium,
                    items: const [
                      DropdownMenuItem(value: BookshelfSortField.title, child: Text('按书名')),
                      DropdownMenuItem(value: BookshelfSortField.author, child: Text('按作者')),
                      DropdownMenuItem(value: BookshelfSortField.addedAt, child: Text('按添加时间')),
                      DropdownMenuItem(value: BookshelfSortField.fileSize, child: Text('按文件大小')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        ref.read(bookshelfSortFieldProvider.notifier).set(v);
                      }
                    },
                  ),
                ),
                IconButton(
                  icon: Icon(
                    sortDesc ? Icons.arrow_downward : Icons.arrow_upward,
                    size: 20,
                  ),
                  onPressed: () {
                    ref.read(bookshelfSortOrderProvider.notifier).toggle();
                  },
                  tooltip: sortDesc ? '降序' : '升序',
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ==========================================
          // 分组方式
          // ==========================================
          const _SectionTitle(title: '分组方式'),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const Icon(Icons.folder_open, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButton<BookshelfGroupMode>(
                    value: groupMode,
                    isExpanded: true,
                    underline: const SizedBox(),
                    style: theme.textTheme.bodyMedium,
                    items: const [
                      DropdownMenuItem(value: BookshelfGroupMode.none, child: Text('不分组')),
                      DropdownMenuItem(value: BookshelfGroupMode.byFormat, child: Text('按格式')),
                      DropdownMenuItem(value: BookshelfGroupMode.byImportTime, child: Text('按添加时间')),
                      DropdownMenuItem(value: BookshelfGroupMode.byAuthor, child: Text('按作者')),
                      DropdownMenuItem(value: BookshelfGroupMode.byFavorite, child: Text('按收藏')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        ref.read(bookshelfGroupProvider.notifier).set(v);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ==========================================
          // 筛选
          // ==========================================
          const _SectionTitle(title: '筛选'),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const Icon(Icons.filter_list, size: 18),
                const SizedBox(width: 8),
                Text('格式', style: theme.textTheme.bodyMedium),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButton<BookFormat?>(
                    value: filterFormat,
                    hint: const Text('全部格式'),
                    isExpanded: true,
                    underline: const SizedBox(),
                    style: theme.textTheme.bodyMedium,
                    items: [
                      const DropdownMenuItem<BookFormat?>(
                        value: null,
                        child: Text('全部'),
                      ),
                      for (final f in BookFormat.values)
                        DropdownMenuItem<BookFormat?>(
                          value: f,
                          child: Text(f.displayName),
                        ),
                    ],
                    onChanged: (v) {
                      ref.read(bookshelfFilterFormatProvider.notifier).set(v);
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<ReadingStatusFilter>(
              segments: const [
                ButtonSegment(
                  value: ReadingStatusFilter.all,
                  label: Text('全部'),
                ),
                ButtonSegment(
                  value: ReadingStatusFilter.unread,
                  label: Text('未读'),
                ),
                ButtonSegment(
                  value: ReadingStatusFilter.reading,
                  label: Text('在读'),
                ),
                ButtonSegment(
                  value: ReadingStatusFilter.finished,
                  label: Text('已读'),
                ),
              ],
              selected: {filterReadingStatus},
              onSelectionChanged: (selected) {
                ref.read(bookshelfFilterReadingStatusProvider.notifier).set(selected.first);
              },
            ),
          ),

          const SizedBox(height: 16),
        ],
      ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}