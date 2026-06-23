import 'package:flutter/material.dart';

class TextSelectionToolbar extends StatelessWidget {
  final String selectedText;
  final Offset anchorPosition;
  final VoidCallback? onCopy;
  final VoidCallback? onHighlight;
  final VoidCallback? onNote;
  final VoidCallback? onSearch;
  final VoidCallback? onReadAloud;
  final VoidCallback? onDismiss;

  const TextSelectionToolbar({
    super.key,
    required this.selectedText,
    required this.anchorPosition,
    this.onCopy,
    this.onHighlight,
    this.onNote,
    this.onSearch,
    this.onReadAloud,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Positioned(
      left: anchorPosition.dx.clamp(16.0, MediaQuery.of(context).size.width - 200),
      top: (anchorPosition.dy - 60).clamp(40.0, double.infinity),
      child: Material(
        elevation: 12,
        borderRadius: BorderRadius.circular(12),
        color: theme.colorScheme.surface,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ToolbarButton(
                icon: Icons.copy,
                label: 'Copy',
                onTap: onCopy,
              ),
              _ToolbarButton(
                icon: Icons.format_paint,
                label: 'Highlight',
                onTap: onHighlight,
              ),
              _ToolbarButton(
                icon: Icons.edit_note,
                label: 'Note',
                onTap: onNote,
              ),
              _ToolbarButton(
                icon: Icons.search,
                label: 'Search',
                onTap: onSearch,
              ),
              _ToolbarButton(
                icon: Icons.volume_up,
                label: 'Read',
                onTap: onReadAloud,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _ToolbarButton({
    required this.icon,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 20,
              color: theme.colorScheme.onSurface.withOpacity(0.7),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 9,
                color: theme.colorScheme.onSurface.withOpacity(0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}