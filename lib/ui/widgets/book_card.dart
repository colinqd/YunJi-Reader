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
              ? theme.colorScheme.primary.withOpacity(0.08)
              : theme.cardColor,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(isSelected ? 0.08 : 0.06),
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
                  // 封面底部标题覆盖层（半透明深色底 + 标题）
                  _buildCoverTitleOverlay(theme, alignBottom: true),
                  // 进度条 overlay（封面底部，置于标题之上）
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
                      color: theme.colorScheme.onSurface.withOpacity(0.5),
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
              color: Colors.black.withOpacity(isSelected ? 0.12 : 0.08),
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
                    color: theme.colorScheme.primary.withOpacity(0.15),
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
  // 列表卡片
  // ============================================================

  Widget _buildListCard(BuildContext context, ThemeData theme) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: isSelected
              ? theme.colorScheme.primary.withOpacity(0.08)
              : theme.cardColor,
        ),
        child: Row(
          children: [
            // 封面缩略图
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 60,
                height: 84,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildCover(theme),
                    _buildCoverTitleOverlay(theme),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
            // 信息区
            Expanded(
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
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withOpacity(0.5),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 6),
                  // 进度条
                  _buildListProgressBar(theme),
                  const SizedBox(height: 4),
                  // 额外信息行
                  Row(
                    children: [
                      _buildInfoChip(theme, book.formatDisplayName, Icons.book_outlined),
                      const SizedBox(width: 10),
                      if (book.pageCount != null)
                        _buildInfoChip(theme, '${book.pageCount}页', Icons.menu_open_outlined),
                      const SizedBox(width: 10),
                      if (book.lastReadAt != null)
                        _buildInfoChip(theme, _formatLastRead(book.lastReadAt!), Icons.access_time),
                    ],
                  ),
                ],
              ),
            ),
            // 右侧操作区
            if (isSelected)
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: theme.colorScheme.primary,
                ),
                child: const Icon(Icons.check, size: 16, color: Colors.white),
              )
            else
              Icon(
                Icons.chevron_right,
                size: 20,
                color: theme.colorScheme.onSurface.withOpacity(0.25),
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
      final file = File(book.coverPath!);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildFallbackCover(theme),
        );
      }
    }
    return _buildFallbackCover(theme);
  }

  Widget _buildFallbackCover(ThemeData theme) {
    return Container(
      color: theme.colorScheme.surfaceVariant,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _formatIcon,
              size: 28,
              color: theme.colorScheme.onSurface.withOpacity(0.3),
            ),
            const SizedBox(height: 4),
            Text(
              book.formatDisplayName,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurface.withOpacity(0.4),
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
              Colors.black.withOpacity(0.65),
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
              Colors.black.withOpacity(0.05),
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
          color: Colors.black.withOpacity(0.5),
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
              color: theme.colorScheme.primary.withOpacity(0.4),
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
              color: theme.colorScheme.primary.withOpacity(0.4),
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
            color: theme.colorScheme.surfaceVariant,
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
  // 信息标签
  // ============================================================

  Widget _buildInfoChip(ThemeData theme, String text, IconData icon) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: theme.colorScheme.onSurface.withOpacity(0.35)),
        const SizedBox(width: 3),
        Text(
          text,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withOpacity(0.4),
            fontSize: 10,
          ),
        ),
      ],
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

  String _formatLastRead(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes}分钟前';
    if (diff.inDays < 1) return '${diff.inHours}小时前';
    if (diff.inDays < 7) return '${diff.inDays}天前';
    return '${dt.month}/${dt.day}';
  }
}