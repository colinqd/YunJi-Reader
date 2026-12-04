import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

class ThemeSwitcher extends ConsumerWidget {
  const ThemeSwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentMode = ref.watch(appThemeModeProvider);
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.readerTheme,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: AppThemeMode.values.map((mode) {
                final isSelected = currentMode == mode;
                return GestureDetector(
                  onTap: () => ref.read(appThemeModeProvider.notifier).set(mode),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 64,
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: isSelected
                          ? theme.colorScheme.primary.withValues(alpha: 0.1)
                          : Colors.transparent,
                      border: Border.all(
                        color: isSelected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outline.withValues(alpha: 0.3),
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      children: [
                        _ThemePreview(mode: mode),
                        const SizedBox(height: 4),
                        Text(
                          _modeLabel(context, mode),
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11,
                            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                            color: isSelected
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  String _modeLabel(BuildContext context, AppThemeMode mode) {
    final l10n = context.l10n;
    switch (mode) {
      case AppThemeMode.light:
        return l10n.settingsThemeLight;
      case AppThemeMode.dark:
        return l10n.settingsThemeDark;
      case AppThemeMode.sepia:
        return l10n.settingsThemeSepia;
      case AppThemeMode.eyeCare:
        return l10n.settingsThemeEyeCare;
      case AppThemeMode.classic:
        return l10n.settingsThemeClassic;
      case AppThemeMode.ink:
        return l10n.settingsThemeInk;
      case AppThemeMode.warmDark:
        return l10n.settingsThemeWarmDark;
    }
  }
}

class _ThemePreview extends StatelessWidget {
  final AppThemeMode mode;

  const _ThemePreview({required this.mode});

  @override
  Widget build(BuildContext context) {
    final bgColor = _bgColor;
    final textColor = _textColor;

    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: textColor.withValues(alpha: 0.2),
        ),
      ),
      child: Center(
        child: Text(
          'Aa',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
      ),
    );
  }

  Color get _bgColor {
    switch (mode) {
      case AppThemeMode.light:
        return Colors.white;
      case AppThemeMode.dark:
        return const Color(0xFF1A1A2E);
      case AppThemeMode.sepia:
        return const Color(0xFFF4ECD8);
      case AppThemeMode.eyeCare:
        return const Color(0xFFE8F0E0);
      case AppThemeMode.classic:
        return const Color(0xFFF5EFD6);
      case AppThemeMode.ink:
        return const Color(0xFF1C1C20);
      case AppThemeMode.warmDark:
        return const Color(0xFF211A14);
    }
  }

  Color get _textColor {
    switch (mode) {
      case AppThemeMode.light:
        return const Color(0xFF1A1A1A);
      case AppThemeMode.dark:
        return const Color(0xFFCDD6F4);
      case AppThemeMode.sepia:
        return const Color(0xFF5B4636);
      case AppThemeMode.eyeCare:
        return const Color(0xFF3A5A3A);
      case AppThemeMode.classic:
        return const Color(0xFF3E2C1C);
      case AppThemeMode.ink:
        return const Color(0xFFB5C7C9);
      case AppThemeMode.warmDark:
        return const Color(0xFFD4C4A8);
    }
  }
}
