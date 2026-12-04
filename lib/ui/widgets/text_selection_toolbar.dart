import 'package:flutter/material.dart';

Future<String?> pickHighlightColor(BuildContext context) => showDialog<String>(
  context: context,
  builder: (context) => const _ColorPickerDialog(),
);

class TextSelectionToolbar extends StatelessWidget {
  final String selectedText;
  final Offset anchorPosition;
  final VoidCallback? onCopy;
  final VoidCallback? onHighlight;
  final ValueChanged<String>? onHighlightWithColor;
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
    this.onHighlightWithColor,
    this.onNote,
    this.onSearch,
    this.onReadAloud,
    this.onDismiss,
  });

  Future<void> _pickColorAndHighlight(BuildContext context) async {
    final color = await pickHighlightColor(context);
    if (color != null) {
      if (onHighlightWithColor != null) {
        onHighlightWithColor!(color);
      } else {
        onHighlight?.call();
      }
    }
  }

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
                icon: Icons.palette,
                label: 'Color',
                onTap: () => _pickColorAndHighlight(context),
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
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 9,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorPickerDialog extends StatelessWidget {
  final List<(String, Color)> colors = const [
    ('#FFEB3B', Color(0xFFFFEB3B)),
    ('#66BB6A', Color(0xFF66BB6A)),
    ('#42A5F5', Color(0xFF42A5F5)),
    ('#EF5350', Color(0xFFEF5350)),
    ('#FFA726', Color(0xFFFFA726)),
    ('#AB47BC', Color(0xFFAB47BC)),
  ];

  const _ColorPickerDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('选择颜色'),
      content: Wrap(
        spacing: 16,
        runSpacing: 16,
        children: colors.map((c) {
          return GestureDetector(
            onTap: () => Navigator.of(context).pop(c.$1),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: c.$2,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
