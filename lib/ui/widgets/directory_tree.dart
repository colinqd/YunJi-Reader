import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../state/library_state.dart';
import '../../state/settings_state.dart';

/// 目录树节点组件：递归展示目录层级结构
/// 支持展开/折叠（持久化）、多层级嵌套
class DirectoryTreeItem extends ConsumerWidget {
  final Directory directory;
  final int depth;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool isBrowsing;

  const DirectoryTreeItem({
    super.key,
    required this.directory,
    this.depth = 0,
    this.onTap,
    this.onLongPress,
    this.isBrowsing = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final expandedState = ref.watch(directoryExpandedStateProvider);
    final isExpanded = expandedState.contains(directory.id);

    final childrenAsync = ref.watch(childDirectoriesProvider(directory.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 目录节点（不显示书籍，只显示目录）
        _buildDirectoryNode(context, ref, theme, isExpanded),
        // 展开时显示递归的子目录
        if (isExpanded)
          childrenAsync.when(
            data: (children) => Column(
              children: [
                for (final child in children)
                  DirectoryTreeItem(
                    directory: child,
                    depth: depth + 1,
                    onTap: onTap,
                    onLongPress: onLongPress,
                    isBrowsing: isBrowsing,
                  ),
              ],
            ),
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: SizedBox(
                height: 16,
                width: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            error: (_, __) => const SizedBox.shrink(),
          ),
      ],
    );
  }

  Widget _buildDirectoryNode(
    BuildContext context,
    WidgetRef ref,
    ThemeData theme,
    bool isExpanded,
  ) {
    final isBrowsingCurrent = isBrowsing;
    return InkWell(
      onTap: () {
        // 切换展开/折叠
        ref.read(directoryExpandedStateProvider.notifier).toggle(directory.id);
        // 触发外部回调（用于右侧刷新）
        onTap?.call();
      },
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.only(
          left: 16.0 + depth * 20.0,
          right: 12,
          top: 10,
          bottom: 10,
        ),
        decoration: BoxDecoration(
          color: isBrowsingCurrent
              ? theme.colorScheme.primary.withOpacity(0.08)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            // 展开/折叠图标
            AnimatedRotation(
              duration: const Duration(milliseconds: 200),
              turns: isExpanded ? 0.25 : 0.0,
              child: Icon(
                Icons.chevron_right,
                size: 20,
                color: theme.colorScheme.onSurface.withOpacity(0.5),
              ),
            ),
            const SizedBox(width: 8),
            // 目录图标
            Icon(
              isExpanded ? Icons.folder_open : Icons.folder,
              size: 22,
              color: isBrowsingCurrent
                  ? theme.colorScheme.primary
                  : theme.colorScheme.primary.withOpacity(0.7),
            ),
            const SizedBox(width: 10),
            // 目录名称
            Expanded(
              child: Text(
                directory.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: isBrowsingCurrent ? FontWeight.w600 : FontWeight.w500,
                  color: isBrowsingCurrent
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
            // 如果有子目录，显示数量
            if (isExpanded)
              _buildChildCountBadge(context, ref, theme),
            // 浏览按钮
            if (isExpanded)
              _buildBrowseButton(context, ref, theme),
          ],
        ),
      ),
    );
  }

  Widget _buildChildCountBadge(
    BuildContext context,
    WidgetRef ref,
    ThemeData theme,
  ) {
    final childrenAsync = ref.watch(childDirectoriesProvider(directory.id));
    final childCount = childrenAsync.whenOrNull(data: (c) => c.length) ?? 0;

    if (childCount == 0) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$childCount',
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 11,
          color: theme.colorScheme.onSurface.withOpacity(0.5),
        ),
      ),
    );
  }

  Widget _buildBrowseButton(
    BuildContext context,
    WidgetRef ref,
    ThemeData theme,
  ) {
    return GestureDetector(
      onTap: () {
        // 导航到该目录的浏览视图
        onTap?.call();
        _navigateToDirectory(ref, directory);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: theme.colorScheme.primary.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          Icons.arrow_forward_ios,
          size: 14,
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }

  void _navigateToDirectory(WidgetRef ref, Directory dir) {
    // 设置当前浏览目录
    ref.read(currentDirectoryIdProvider.notifier).state = dir.id;
    // 构建面包屑
    ref.read(directoryBreadcrumbProvider.notifier).state = [
      BreadcrumbItem(id: dir.id, name: dir.name),
    ];
  }
}

/// 根层级目录树：展示所有根目录
class DirectoryTreeRoot extends ConsumerWidget {
  final VoidCallback? onDirectoryTap;

  const DirectoryTreeRoot({super.key, this.onDirectoryTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final directoriesAsync = ref.watch(rootDirectoriesProvider);
    final theme = Theme.of(context);

    return directoriesAsync.when(
      data: (directories) {
        if (directories.isEmpty) {
          return _buildEmptyState(context, theme);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final dir in directories)
              DirectoryTreeItem(
                directory: dir,
                depth: 0,
                onTap: onDirectoryTap,
              ),
          ],
        );
      },
      loading: () => Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: theme.colorScheme.primary,
            ),
          ),
        ),
      ),
      error: (_, __) => const SizedBox.shrink(),
    );
  }

  Widget _buildEmptyState(BuildContext context, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.folder_outlined,
            size: 36,
            color: theme.colorScheme.onSurface.withOpacity(0.25),
          ),
          const SizedBox(height: 8),
          Text(
            '暂无目录',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withOpacity(0.4),
            ),
          ),
        ],
      ),
    );
  }
}