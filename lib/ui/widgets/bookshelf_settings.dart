import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/settings_state.dart';

class BookshelfSettingsSheet extends ConsumerWidget {
  const BookshelfSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final density = ref.watch(bookshelfDensityProvider);
    final groupMode = ref.watch(bookshelfGroupProvider);
    final sortDesc = ref.watch(bookshelfSortOrderProvider);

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
                color: theme.colorScheme.onSurface.withOpacity(0.15),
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
          // 布局密度
          // ==========================================
          _SectionTitle(title: '布局密度'),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<BookshelfDensity>(
              segments: const [
                ButtonSegment(
                  value: BookshelfDensity.compact,
                  label: Text('紧凑'),
                  icon: Icon(Icons.grid_view, size: 18),
                ),
                ButtonSegment(
                  value: BookshelfDensity.comfortable,
                  label: Text('舒适'),
                  icon: Icon(Icons.grid_view_rounded, size: 18),
                ),
                ButtonSegment(
                  value: BookshelfDensity.adaptive,
                  label: Text('自适应'),
                  icon: Icon(Icons.auto_awesome, size: 18),
                ),
                ButtonSegment(
                  value: BookshelfDensity.coverOnly,
                  label: Text('封面'),
                  icon: Icon(Icons.auto_stories, size: 18),
                ),
              ],
              selected: {density},
              onSelectionChanged: (selected) {
                ref.read(bookshelfDensityProvider.notifier).set(selected.first);
              },
            ),
          ),

          const SizedBox(height: 16),

          // ==========================================
          // 排序方式
          // ==========================================
          _SectionTitle(title: '排序方式'),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const Icon(Icons.sort_by_alpha, size: 18),
                const SizedBox(width: 8),
                Text('按书名', style: theme.textTheme.bodyMedium),
                const Spacer(),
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
          _SectionTitle(title: '分组方式'),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<BookshelfGroupMode>(
              segments: const [
                ButtonSegment(
                  value: BookshelfGroupMode.none,
                  label: Text('不分组'),
                  icon: Icon(Icons.list, size: 18),
                ),
                ButtonSegment(
                  value: BookshelfGroupMode.byFormat,
                  label: Text('按格式'),
                  icon: Icon(Icons.category, size: 18),
                ),
                ButtonSegment(
                  value: BookshelfGroupMode.byImportTime,
                  label: Text('按时间'),
                  icon: Icon(Icons.calendar_today, size: 18),
                ),
              ],
              selected: {groupMode},
              onSelectionChanged: (selected) {
                ref.read(bookshelfGroupProvider.notifier).set(selected.first);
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