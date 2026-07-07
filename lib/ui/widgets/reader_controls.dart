import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../../state/library_state.dart';
import '../../models/reader_settings.dart';

/// 阅读器控件栏位置：顶部工具栏 / 底部进度栏
enum ReaderControlsPosition { top, bottom }

class ReaderControls extends ConsumerWidget {
  final VoidCallback? onBack;
  final VoidCallback? onToc;
  final VoidCallback? onSearch;
  final VoidCallback? onBookmark;
  final VoidCallback? onOcrReflow;
  final VoidCallback? onEncoding;
  final void Function(String)? onMenuSelected;
  final double progress;
  final String? chapterTitle;
  final int? currentPage;
  final int? totalPages;
  final bool hasBookmark;
  /// 指定显示位置：top 只显示顶部工具栏，bottom 只显示底部进度栏
  final ReaderControlsPosition position;
  /// 是否为文本格式：true 显示缩放/字号控件；false（PDF/图片/音频）只显示进度
  final bool showTextControls;

  const ReaderControls({
    super.key,
    this.onBack,
    this.onToc,
    this.onSearch,
    this.onBookmark,
    this.onOcrReflow,
    this.onEncoding,
    this.onMenuSelected,
    required this.progress,
    this.chapterTitle,
    this.currentPage,
    this.totalPages,
    this.hasBookmark = false,
    this.position = ReaderControlsPosition.top,
    this.showTextControls = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(readerSettingsProvider);
    final theme = Theme.of(context);
    final l10n = context.l10n;

    if (position == ReaderControlsPosition.bottom) {
      return _buildBottomBar(context, theme, settings, ref, l10n);
    }
    return _buildTopBar(context, theme, settings, l10n);
  }

  Widget _buildTopBar(BuildContext context, ThemeData theme, ReaderSettings settings, AppLocalizations l10n) {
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
            tooltip: l10n.readerBack,
          ),
          const SizedBox(width: 4),
          IconButton(
            icon: const Icon(Icons.format_list_bulleted),
            onPressed: onToc,
            tooltip: l10n.readerToc,
          ),
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: onSearch,
            tooltip: l10n.readerSearch,
          ),
          IconButton(
            icon: Icon(hasBookmark ? Icons.bookmark : Icons.bookmark_outline,
                color: hasBookmark ? theme.colorScheme.primary : null),
            onPressed: onBookmark,
            tooltip: l10n.readerAddBookmark,
          ),
          if (onOcrReflow != null)
            IconButton(
              icon: const Icon(Icons.text_snippet_outlined),
              onPressed: onOcrReflow,
              tooltip: 'OCR 再排版',
            ),
          if (onEncoding != null)
            IconButton(
              icon: const Icon(Icons.translate),
              onPressed: onEncoding,
              tooltip: '编码',
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: onMenuSelected,
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'settings',
                child: ListTile(
                  leading: const Icon(Icons.tune),
                  title: Text(l10n.readerSettings),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'bookmarks',
                child: ListTile(
                  leading: const Icon(Icons.bookmarks),
                  title: Text(l10n.readerViewBookmarks),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'highlights',
                child: ListTile(
                  leading: const Icon(Icons.highlight),
                  title: Text(l10n.readerViewHighlights),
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
    AppLocalizations l10n,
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
          if (settings.showProgressBar)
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
                if (showTextControls) ...[
                  _buildZoomControl(context, theme, settings, ref, l10n),
                  const SizedBox(width: 8),
                  _buildFontSizeControl(context, theme, settings, ref),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildZoomControl(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
    AppLocalizations l10n,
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
                .setZoomLevel(settings.zoomLevel - 0.1),
            borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
            child: Tooltip(
              message: l10n.readerZoomOut,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Icon(Icons.zoom_out, size: 14),
              ),
            ),
          ),
          InkWell(
            onTap: () => ref.read(readerSettingsProvider.notifier).setZoomLevel(1.0),
            child: Tooltip(
              message: l10n.readerZoomReset,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  '${(settings.zoomLevel * 100).toInt()}%',
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
          InkWell(
            onTap: () => ref.read(readerSettingsProvider.notifier)
                .setZoomLevel(settings.zoomLevel + 0.1),
            borderRadius: const BorderRadius.horizontal(right: Radius.circular(12)),
            child: Tooltip(
              message: l10n.readerZoomIn,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Icon(Icons.zoom_in, size: 14),
              ),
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