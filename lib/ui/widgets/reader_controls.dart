import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/library_state.dart';
import '../../models/reader_settings.dart';

class ReaderControls extends ConsumerWidget {
  final VoidCallback? onBack;
  final VoidCallback? onToc;
  final VoidCallback? onSearch;
  final VoidCallback? onBookmark;
  final double progress;
  final String? chapterTitle;
  final int? currentPage;
  final int? totalPages;

  const ReaderControls({
    super.key,
    this.onBack,
    this.onToc,
    this.onSearch,
    this.onBookmark,
    required this.progress,
    this.chapterTitle,
    this.currentPage,
    this.totalPages,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(readerSettingsProvider);
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildTopBar(context, theme, settings),
        _buildBottomBar(context, theme, settings, ref),
      ],
    );
  }

  Widget _buildTopBar(BuildContext context, ThemeData theme, ReaderSettings settings) {
    return Container(
      height: 56 + MediaQuery.of(context).padding.top,
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: onBack,
            tooltip: 'Back to library',
          ),
          const SizedBox(width: 4),
          IconButton(
            icon: const Icon(Icons.format_list_bulleted),
            onPressed: onToc,
            tooltip: 'Table of contents',
          ),
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: onSearch,
            tooltip: 'Search in book',
          ),
          IconButton(
            icon: const Icon(Icons.bookmark_outline),
            onPressed: onBookmark,
            tooltip: 'Add bookmark',
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'settings',
                child: ListTile(
                  leading: Icon(Icons.tune),
                  title: Text('Reading Settings'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'bookmarks',
                child: ListTile(
                  leading: Icon(Icons.bookmarks),
                  title: Text('View Bookmarks'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'highlights',
                child: ListTile(
                  leading: Icon(Icons.highlight),
                  title: Text('View Highlights'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    return Container(
      height: 52 + MediaQuery.of(context).padding.bottom,
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              height: 24,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                ),
                child: Slider(
                  value: progress,
                  onChanged: (value) {},
                ),
              ),
            ),
          ),
          SizedBox(
            height: 28,
            child: Row(
              children: [
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    chapterTitle ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withOpacity(0.6),
                      fontSize: 11,
                    ),
                  ),
                ),
                if (currentPage != null && totalPages != null)
                  Text(
                    '$currentPage / $totalPages',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withOpacity(0.6),
                      fontSize: 11,
                    ),
                  ),
                const SizedBox(width: 8),
                _buildFontSizeControl(context, theme, settings, ref),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFontSizeControl(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    return Container(
      height: 24,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => ref.read(readerSettingsProvider.notifier)
                .setFontSize(settings.fontSize - 1),
            borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text('A', style: TextStyle(fontSize: 10)),
            ),
          ),
          Text(
            '${settings.fontSize.toInt()}',
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
          ),
          InkWell(
            onTap: () => ref.read(readerSettingsProvider.notifier)
                .setFontSize(settings.fontSize + 1),
            borderRadius: const BorderRadius.horizontal(right: Radius.circular(12)),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text('A', style: TextStyle(fontSize: 14)),
            ),
          ),
        ],
      ),
    );
  }
}