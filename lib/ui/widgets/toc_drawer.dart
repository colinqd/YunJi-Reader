import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';

class TocItem {
  final String id;
  final String title;
  final int pageNumber;
  final List<TocItem>? children;
  final int? level;

  const TocItem({
    required this.id,
    required this.title,
    required this.pageNumber,
    this.children,
    this.level = 0,
  });
}

class TocDrawer extends StatelessWidget {
  final List<TocItem> chapters;
  final String? currentChapterId;
  final void Function(TocItem)? onChapterSelected;

  const TocDrawer({
    super.key,
    required this.chapters,
    this.currentChapterId,
    this.onChapterSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
              child: Text(
                l10n.readerTocHeader,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: chapters.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          'No table of contents available',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: chapters.length,
                      itemBuilder: (context, index) {
                        return _buildTocItem(context, chapters[index], theme);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTocItem(BuildContext context, TocItem item, ThemeData theme) {
    final isSelected = item.id == currentChapterId;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => onChapterSelected?.call(item),
          child: Container(
            padding: EdgeInsets.only(
              left: 16 + ((item.level ?? 0) * 12),
              right: 16,
              top: 10,
              bottom: 10,
            ),
            color: isSelected
                ? theme.colorScheme.primary.withValues(alpha: 0.08)
                : Colors.transparent,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: isSelected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  item.pageNumber.toString(),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (item.children != null && item.children!.isNotEmpty)
          ...item.children!.map(
            (child) => _buildTocItem(context, child, theme),
          ),
      ],
    );
  }
}
