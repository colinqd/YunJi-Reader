import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../../state/library_state.dart';
import '../../models/reader_settings.dart';
import 'pro_unlock.dart';
import 'zoom_indicator_bar.dart';

/// 阅读器控件栏位置：顶部工具栏 / 底部进度栏
enum ReaderControlsPosition { top, bottom }

class ReaderControls extends ConsumerWidget {
  final VoidCallback? onBack;
  final VoidCallback? onToc;
  final VoidCallback? onSearch;
  final VoidCallback? onBookmark;
  final VoidCallback? onOcrReflow;
  final VoidCallback? onEncoding;
  final VoidCallback? onTtsToggle;
  final bool isTtsPlaying;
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
  /// 页面级缩放回调（PDF/图片格式使用）
  final VoidCallback? onPageZoomIn;
  final VoidCallback? onPageZoomOut;
  final VoidCallback? onPageZoomReset;
  /// 当前页面缩放比例（用于显示百分比）
  final double pageZoomScale;
  /// 智能居中切换
  final VoidCallback? onSmartCenter;
  final bool smartCenterEnabled;

  const ReaderControls({
    super.key,
    this.onBack,
    this.onToc,
    this.onSearch,
    this.onBookmark,
    this.onOcrReflow,
    this.onEncoding,
    this.onTtsToggle,
    this.isTtsPlaying = false,
    this.onMenuSelected,
    required this.progress,
    this.chapterTitle,
    this.currentPage,
    this.totalPages,
    this.hasBookmark = false,
    this.position = ReaderControlsPosition.top,
    this.showTextControls = true,
    this.onPageZoomIn,
    this.onPageZoomOut,
    this.onPageZoomReset,
    this.pageZoomScale = 1.0,
    this.onSmartCenter,
    this.smartCenterEnabled = true,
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
            color: Colors.black.withValues(alpha: 0.05),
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
          if (onTtsToggle != null)
            IconButton(
              icon: Icon(isTtsPlaying ? Icons.pause_circle_filled : Icons.play_circle_outline),
              onPressed: onTtsToggle,
              tooltip: '语音朗读',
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
            color: Colors.black.withValues(alpha: 0.05),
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
          LayoutBuilder(
            builder: (context, constraints) {
              // 窄屏收窄缩放滑条，并隐藏次要的居中按钮，避免底栏横向溢出。
              final compact = constraints.maxWidth < 420;
              final sliderWidth = compact ? 48.0 : 80.0;
              return SizedBox(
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
                          color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                          fontSize: 11,
                        ),
                      ),
                    ),
                    if (currentPage != null && totalPages != null)
                      Text(
                        '$currentPage / $totalPages',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                          fontSize: 11,
                        ),
                      ),
                    const SizedBox(width: 8),
                    if (onSmartCenter != null && !compact) ...[
                      InkWell(
                        onTap: onSmartCenter,
                        child: Icon(
                          smartCenterEnabled ? Icons.center_focus_strong : Icons.center_focus_weak,
                          size: 16,
                          color: smartCenterEnabled
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (showTextControls) ...[
                      ZoomIndicatorBar(
                        value: settings.zoomLevel,
                        min: 0.5,
                        max: 3.0,
                        sliderWidth: sliderWidth,
                        onChanged: (v) => ref.read(readerSettingsProvider.notifier).setZoomLevel(v),
                        onReset: () => ref.read(readerSettingsProvider.notifier).setZoomLevel(1.0),
                      ),
                      const SizedBox(width: 8),
                      _buildFontSizeControl(context, theme, settings, ref),
                    ] else ...[
                      ZoomIndicatorBar(
                        value: pageZoomScale,
                        min: 0.5,
                        max: 5.0,
                        step: 0.2,
                        sliderWidth: sliderWidth,
                        onChanged: (v) => ref.read(readerSettingsProvider.notifier).setPageZoomLevel(v),
                        onReset: () => ref.read(readerSettingsProvider.notifier).setPageZoomLevel(1.0),
                      ),
                      const SizedBox(width: 8),
                      _buildPageFontSizeControl(context, theme, ref),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  /// 正文字号调节（文本格式）
  Widget _buildFontSizeControl(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    final notifier = ref.read(readerSettingsProvider.notifier);
    return Container(
      height: 24,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _zoomButton(
            Icons.text_decrease,
            settings.fontSize > 8 ? () => notifier.setFontSize(settings.fontSize - 1) : null,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '${settings.fontSize.toInt()}',
              style: theme.textTheme.labelSmall,
            ),
          ),
          _zoomButton(
            Icons.text_increase,
            settings.fontSize < 36 ? () => notifier.setFontSize(settings.fontSize + 1) : null,
          ),
        ],
      ),
    );
  }

  /// 页面缩放调节（PDF/图片格式）
  Widget _buildPageFontSizeControl(
    BuildContext context,
    ThemeData theme,
    WidgetRef ref,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _zoomButton(Icons.remove, onPageZoomOut),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '${(pageZoomScale * 100).toInt()}%',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _zoomButton(Icons.add, onPageZoomIn),
        ],
      ),
    );
  }

  Widget _zoomButton(IconData icon, VoidCallback? onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(icon, size: 16),
      ),
    );
  }
}

/// 朗读语速快捷调节浮层
/// 独立于工具栏，避免窄屏上顶部图标拥挤溢出。
class TtsRateControl extends ConsumerWidget {
  const TtsRateControl({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(readerSettingsProvider);
    final theme = Theme.of(context);
    final l10n = context.l10n;
    const presets = <double>[0.3, 0.4, 0.5, 0.65, 0.8, 1.0];
    final current = settings.ttsSpeechRate;

    return Material(
      color: theme.colorScheme.surface,
      elevation: 3,
      borderRadius: BorderRadius.circular(16),
      child: PopupMenuButton<double>(
        tooltip: l10n.readerTtsSpeechRate,
        onSelected: (value) async {
          if (!await ensurePro(context, ref, '朗读语速调节')) return;
          ref.read(readerSettingsProvider.notifier).setTtsSpeechRate(value);
          // 同步到共享服务，下一次朗读立即使用新语速。
          unawaited(ref.read(ttsServiceProvider).setRate(value));
        },
        itemBuilder: (context) => presets
            .map((value) => PopupMenuItem<double>(
                  value: value,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 56,
                        child: Text('${(value * 2).toStringAsFixed(1)}×'),
                      ),
                      if ((current - value).abs() < 0.001)
                        Icon(Icons.check, size: 18, color: theme.colorScheme.primary),
                    ],
                  ),
                ))
            .toList(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.speed, size: 16, color: theme.colorScheme.primary),
              const SizedBox(width: 4),
              Text(
                '${(current * 2).toStringAsFixed(1)}×',
                style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}