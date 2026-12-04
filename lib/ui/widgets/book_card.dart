import 'dart:io';

import 'package:flutter/material.dart';
import '../../models/book.dart';

class BookCard extends StatelessWidget {
  final BookUiModel book;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool isSelected;
  final bool isGridView;
  final bool coverOnly;

  const BookCard({
    super.key,
    required this.book,
    this.onTap,
    this.onLongPress,
    this.isSelected = false,
    this.isGridView = true,
    this.coverOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (!isGridView) {
      return _buildListCard(context, theme);
    }
    if (coverOnly) {
      return _buildCoverOnlyCard(context, theme);
    }
    return _buildGridCard(context, theme);
  }

  // ============================================================
  // 网格卡片（舒适模式）
  // ============================================================

  Widget _buildGridCard(BuildContext context, ThemeData theme) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.08)
              : theme.cardColor,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isSelected ? 0.08 : 0.06),
              blurRadius: isSelected ? 12 : 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 封面区域（比例 2:3）
            Expanded(
              child: Stack(
                children: [
                  _buildCover(theme),
                  // 信息区已显示书名，网格卡不再重复绘制封面标题覆盖层。
                  // 进度条 overlay（封面底部）
                  _buildCoverProgressOverlay(theme),
                  // 格式标签（右下角）
                  _buildFormatBadge(theme),
                  // 未读角标（右上角）
                  if (book.readingProgress == 0) _buildUnreadBadge(theme),
                  // 选中标记
                  if (isSelected) _buildSelectedCheck(theme),
                ],
              ),
            ),
            // 信息区（2行）
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      fontSize: 12,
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

  // ============================================================
  // 封面模式卡片
  // ============================================================

  Widget _buildCoverOnlyCard(BuildContext context, ThemeData theme) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isSelected ? 0.12 : 0.08),
              blurRadius: isSelected ? 12 : 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AspectRatio(
                aspectRatio: 2 / 3,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildCover(theme),
                    _buildCoverTitleOverlay(theme, alignBottom: true),
                    // 格式标签（右下角）
                    _buildFormatBadge(theme),
                  ],
                ),
              ),
            ),
            // 选中标记
            if (isSelected)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: theme.colorScheme.primary.withValues(alpha: 0.15),
                    border: Border.all(
                      color: theme.colorScheme.primary,
                      width: 2.5,
                    ),
                  ),
                ),
              ),
            if (isSelected) _buildSelectedCheck(theme),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 列表卡片（紧凑布局：40×56 封面 + 单行信息 + 进度条 + 右箭头）
  // ============================================================

  Widget _buildListCard(BuildContext context, ThemeData theme) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.08)
              : Colors.transparent,
        ),
        child: Row(
          children: [
            // 40×56 封面缩略图 + 格式徽章
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    width: 40,
                    height: 56,
                    child: _buildCover(theme),
                  ),
                ),
                // 紧凑格式徽章（右下角）
                _buildCompactFormatBadge(theme),
              ],
            ),
            const SizedBox(width: 12),
            // 信息区：标题 + 作者（紧凑两行）
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      fontSize: 12,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  // 紧凑进度条
                  _buildListProgressBar(theme),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // 右侧：选中标记或右箭头
            if (isSelected)
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: theme.colorScheme.primary,
                ),
                child: const Icon(Icons.check, size: 14, color: Colors.white),
              )
            else
              Icon(
                Icons.chevron_right,
                size: 20,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.25),
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 封面组件
  // ============================================================

  Widget _buildCover(ThemeData theme) {
    if (book.coverPath != null && book.coverPath!.isNotEmpty) {
      return Image.file(
        File(book.coverPath!),
        fit: BoxFit.cover,
        cacheWidth: 240, // 限制解码分辨率，避免完整分辨率图片占满内存
        errorBuilder: (_, __, ___) => _buildFallbackCover(theme),
      );
    }
    return _buildFallbackCover(theme);
  }

  Widget _buildFallbackCover(ThemeData theme) {
    return Container(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _formatIcon,
              size: 28,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 4),
            Text(
              book.formatDisplayName,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                fontSize: 9,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 封面标题覆盖层（半透明渐变底 + 标题）
  // ============================================================

  /// 在封面上叠加标题：底部渐变蒙层 + 标题文字
  /// - 真实封面图：底部渐变保证标题清晰可读
  /// - 兜底封面：底部条状背景，避免遮挡中心图标
  Widget _buildCoverTitleOverlay(ThemeData theme, {bool alignBottom = true}) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.black.withValues(alpha: 0.65),
            ],
            stops: const [0.0, 0.6],
          ),
        ),
        child: Text(
          book.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            height: 1.15,
            letterSpacing: 0.2,
            shadows: [
              Shadow(
                color: Colors.black54,
                blurRadius: 2,
                offset: Offset(0, 1),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // 封面底部进度条 overlay
  // ============================================================

  Widget _buildCoverProgressOverlay(ThemeData theme) {
    final progress = book.readingProgress;
    if (progress <= 0) return const SizedBox.shrink();

    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        height: 3,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.black.withValues(alpha: 0.05),
            ],
          ),
        ),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: progress.clamp(0.0, 1.0),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(2),
                bottomRight: Radius.circular(2),
              ),
              color: progress >= 1.0
                  ? const Color(0xFF4CAF50)
                  : theme.colorScheme.primary,
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // 格式标签
  // ============================================================

  Widget _buildFormatBadge(ThemeData theme) {
    return Positioned(
      right: 6,
      bottom: 6,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          book.formatDisplayName,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 9,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }

  // ============================================================
  // 紧凑格式徽章（用于 List 卡片小封面）
  // ============================================================

  /// 紧凑格式徽章（用于 List 卡片小封面）
  Widget _buildCompactFormatBadge(ThemeData theme) {
    return Positioned(
      right: 0,
      bottom: 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.6),
          borderRadius: const BorderRadius.only(
            bottomRight: Radius.circular(6),
          ),
        ),
        child: Text(
          book.formatDisplayName,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 7,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  // ============================================================
  // 未读角标
  // ============================================================

  Widget _buildUnreadBadge(ThemeData theme) {
    return Positioned(
      top: 8,
      right: 8,
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: theme.colorScheme.primary,
          boxShadow: [
            BoxShadow(
              color: theme.colorScheme.primary.withValues(alpha: 0.4),
              blurRadius: 4,
              spreadRadius: 1,
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 选中标记
  // ============================================================

  Widget _buildSelectedCheck(ThemeData theme) {
    return Positioned(
      top: 8,
      right: 8,
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: theme.colorScheme.primary,
          boxShadow: [
            BoxShadow(
              color: theme.colorScheme.primary.withValues(alpha: 0.4),
              blurRadius: 6,
            ),
          ],
        ),
        child: const Icon(Icons.check, size: 15, color: Colors.white),
      ),
    );
  }

  // ============================================================
  // 列表进度条
  // ============================================================

  Widget _buildListProgressBar(ThemeData theme) {
    final progress = book.readingProgress;
    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          height: 4,
          width: constraints.maxWidth,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(2),
            color: theme.colorScheme.surfaceContainerHighest,
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: progress.clamp(0.0, 1.0),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                color: progress >= 1.0
                    ? const Color(0xFF4CAF50)
                    : theme.colorScheme.primary,
              ),
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // 辅助方法
  // ============================================================

  IconData get _formatIcon {
    switch (book.format) {
      case BookFormat.epub:
        return Icons.book;
      case BookFormat.pdf:
        return Icons.picture_as_pdf;
      case BookFormat.mobi:
      case BookFormat.azw3:
        return Icons.menu_book;
      case BookFormat.txt:
        return Icons.article;
      case BookFormat.comic:
        return Icons.auto_stories;
      case BookFormat.image:
        return Icons.image;
      case BookFormat.audio:
        return Icons.music_note;
      default:
        return Icons.insert_drive_file;
    }
  }
}