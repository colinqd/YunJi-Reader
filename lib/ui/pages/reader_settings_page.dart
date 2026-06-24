import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_localizations.dart';
import '../../models/reader_settings.dart';
import '../../state/library_state.dart';
import 'settings_page.dart';

/// 阅读设置页面：仅包含与阅读相关的设置项
/// 从阅读器菜单进入，回退时返回阅读器
class ReaderSettingsPage extends ConsumerWidget {
  const ReaderSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(readerSettingsProvider);
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.readerSettings),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _buildSectionHeader(context, theme, l10n.settingsReader, Icons.auto_stories),
          _buildFontSelector(context, theme, settings, ref),
          _buildFontSizeSlider(context, theme, settings, ref),
          _buildLineHeightSlider(context, theme, settings, ref),
          _buildParagraphSpacingSlider(context, theme, settings, ref),
          _buildMarginSetting(context, theme, settings, ref),
          _buildPageModeSelector(context, theme, settings, ref),
          _buildBrightnessSlider(context, theme, settings, ref),
          _buildDisplayToggles(context, theme, settings, ref),
          _buildTtsToggle(context, theme, settings, ref),
          _buildAutoScrollSettings(context, theme, settings, ref),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(
    BuildContext context,
    ThemeData theme,
    String title,
    IconData icon,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  // 以下方法直接复用 settings_page.dart 中的私有方法实现
  // 通过重写内部逻辑（这里重新实现以保持页面自包含）

  Widget _buildFontSelector(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    final l10n = context.l10n;
    final fonts = [
      (l10n.readerFontSystem, 'SystemDefault'),
      (l10n.readerFontSerif, 'SourceHanSerif'),
      (l10n.readerFontSans, 'SourceHanSans'),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: ListTile(
          leading: const Icon(Icons.font_download),
          title: Text(l10n.settingsFontFamily),
          subtitle: Text(_fontFamilyLabel(l10n, settings.fontFamily)),
          trailing: const Icon(Icons.chevron_right, size: 18),
          onTap: () {
            showDialog(
              context: context,
              builder: (context) => SimpleDialog(
                title: Text(l10n.settingsFontFamily),
                children: fonts
                    .map((f) => SimpleDialogOption(
                          onPressed: () {
                            ref.read(readerSettingsProvider.notifier).setFontFamily(f.$2);
                            Navigator.of(context).pop();
                          },
                          child: Text(
                            f.$1,
                            style: TextStyle(
                              fontWeight: settings.fontFamily == f.$2
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ))
                    .toList(),
              ),
            );
          },
        ),
      ),
    );
  }

  String _fontFamilyLabel(AppLocalizations l10n, String family) {
    switch (family) {
      case 'SourceHanSerif':
        return l10n.readerFontSerif;
      case 'SourceHanSans':
        return l10n.readerFontSans;
      case 'SystemDefault':
      default:
        return l10n.readerFontSystem;
    }
  }

  Widget _buildFontSizeSlider(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(l10n.settingsFontSize),
                  Text(
                    '${settings.fontSize.toInt()}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Slider(
                value: settings.fontSize,
                min: 8,
                max: 36,
                divisions: 28,
                label: '${settings.fontSize.toInt()}',
                onChanged: (value) {
                  ref.read(readerSettingsProvider.notifier).setFontSize(value);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLineHeightSlider(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(l10n.settingsLineHeight),
                  Text(
                    settings.lineHeight.toStringAsFixed(1),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Slider(
                value: settings.lineHeight,
                min: 1.0,
                max: 3.0,
                divisions: 20,
                label: settings.lineHeight.toStringAsFixed(1),
                onChanged: (value) {
                  ref.read(readerSettingsProvider.notifier).setLineHeight(value);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildParagraphSpacingSlider(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(l10n.readerParagraphSpacing),
                  Text(
                    settings.paragraphSpacing.toStringAsFixed(0),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Slider(
                value: settings.paragraphSpacing,
                min: 0,
                max: 32,
                divisions: 32,
                label: settings.paragraphSpacing.toStringAsFixed(0),
                onChanged: (value) {
                  ref.read(readerSettingsProvider.notifier)
                      .updateSettings(settings.copyWith(paragraphSpacing: value));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMarginSetting(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.readerMarginLabel),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 150,
                    child: _MarginSlider(
                      label: l10n.readerMarginTop,
                      value: settings.marginTop,
                      onChanged: (v) => ref.read(readerSettingsProvider.notifier).updateSettings(
                            settings.copyWith(marginTop: v),
                          ),
                    ),
                  ),
                  SizedBox(
                    width: 150,
                    child: _MarginSlider(
                      label: l10n.readerMarginBottom,
                      value: settings.marginBottom,
                      onChanged: (v) => ref.read(readerSettingsProvider.notifier).updateSettings(
                            settings.copyWith(marginBottom: v),
                          ),
                    ),
                  ),
                  SizedBox(
                    width: 150,
                    child: _MarginSlider(
                      label: l10n.readerMarginLeft,
                      value: settings.marginLeft,
                      onChanged: (v) => ref.read(readerSettingsProvider.notifier).updateSettings(
                            settings.copyWith(marginLeft: v),
                          ),
                    ),
                  ),
                  SizedBox(
                    width: 150,
                    child: _MarginSlider(
                      label: l10n.readerMarginRight,
                      value: settings.marginRight,
                      onChanged: (v) => ref.read(readerSettingsProvider.notifier).updateSettings(
                            settings.copyWith(marginRight: v),
                          ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPageModeSelector(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.settingsPageTurnMode),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 100,
                    child: _ModeChip(
                      icon: Icons.swipe,
                      label: l10n.settingsPageTurnSlide,
                      isSelected: settings.pageMode == PageMode.slide,
                      onTap: () => ref.read(readerSettingsProvider.notifier).setPageMode(PageMode.slide),
                    ),
                  ),
                  SizedBox(
                    width: 100,
                    child: _ModeChip(
                      icon: Icons.view_stream,
                      label: l10n.settingsPageTurnVertical,
                      isSelected: settings.pageMode == PageMode.scroll,
                      onTap: () => ref.read(readerSettingsProvider.notifier).setPageMode(PageMode.scroll),
                    ),
                  ),
                  SizedBox(
                    width: 100,
                    child: _ModeChip(
                      icon: Icons.book,
                      label: l10n.settingsPageTurnCurl,
                      isSelected: settings.pageMode == PageMode.simulation,
                      onTap: () => ref.read(readerSettingsProvider.notifier).setPageMode(PageMode.simulation),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBrightnessSlider(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(l10n.settingsDefaultBrightness),
                  Text(
                    '${(settings.brightness * 100).toInt()}%',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Slider(
                value: settings.brightness,
                min: 0.1,
                max: 1.0,
                divisions: 9,
                label: '${(settings.brightness * 100).toInt()}%',
                onChanged: (value) {
                  ref.read(readerSettingsProvider.notifier)
                      .updateSettings(settings.copyWith(brightness: value));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDisplayToggles(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: Column(
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.linear_scale),
              title: Text(l10n.settingsShowProgressBar),
              value: settings.showProgressBar,
              onChanged: (_) => ref.read(readerSettingsProvider.notifier).toggleProgressBar(),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            SwitchListTile(
              secondary: const Icon(Icons.battery_full),
              title: Text(l10n.settingsShowBatteryTime),
              value: settings.showBatteryTime,
              onChanged: (_) => ref.read(readerSettingsProvider.notifier).toggleBatteryTime(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTtsToggle(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: SwitchListTile(
          secondary: const Icon(Icons.record_voice_over),
          title: Text(l10n.readerEnableTts),
          subtitle: Text(l10n.readerTtsNotImplemented),
          value: settings.enableTts,
          onChanged: (v) => ref.read(readerSettingsProvider.notifier).setTtsEnabled(v),
        ),
      ),
    );
  }

  Widget _buildAutoScrollSettings(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: Column(
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.swap_vert),
              title: Text(l10n.readerEnableAutoScroll),
              value: settings.enableAutoScroll,
              onChanged: (v) => ref.read(readerSettingsProvider.notifier).setAutoScrollEnabled(v),
            ),
            if (settings.enableAutoScroll)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(l10n.readerAutoScrollSpeed),
                        Text(
                          settings.autoScrollSpeed.toStringAsFixed(0),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: settings.autoScrollSpeed,
                      min: 10,
                      max: 200,
                      divisions: 19,
                      label: settings.autoScrollSpeed.toStringAsFixed(0),
                      onChanged: (v) => ref.read(readerSettingsProvider.notifier).setAutoScrollSpeed(v),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 边距滑块
class _MarginSlider extends StatelessWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  const _MarginSlider({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withOpacity(0.5),
          ),
        ),
        SizedBox(
          height: 24,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
            ),
            child: Slider(
              value: value.clamp(0.0, 64.0),
              min: 0,
              max: 64,
              onChanged: onChanged,
            ),
          ),
        ),
        Text(
          '${value.toInt()}',
          style: theme.textTheme.labelSmall,
        ),
      ],
    );
  }
}

/// 翻页模式选择 chip
class _ModeChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _ModeChip({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: isSelected
              ? theme.colorScheme.primary.withOpacity(0.1)
              : theme.colorScheme.surfaceVariant.withOpacity(0.5),
          border: Border.all(
            color: isSelected
                ? theme.colorScheme.primary
                : theme.colorScheme.outline.withOpacity(0.2),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 20,
              color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurface.withOpacity(0.6),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurface.withOpacity(0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
