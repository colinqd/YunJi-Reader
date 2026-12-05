import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/reader/font_manager.dart';
import '../../l10n/app_localizations.dart';
import '../../models/reader_settings.dart';
import '../../state/library_state.dart';
import '../widgets/pro_unlock.dart';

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
          _buildCustomFontsSection(context, theme, settings, ref),
          _buildFontSizeSlider(context, theme, settings, ref),
          _buildLineHeightSlider(context, theme, settings, ref),
          _buildParagraphSpacingSlider(context, theme, settings, ref),
          _buildMarginSetting(context, theme, settings, ref),
          _buildPageModeSelector(context, theme, settings, ref),
          _buildReaderThemeSelector(context, theme, settings, ref),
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

  Widget _buildCustomFontsSection(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    final registeredFonts = FontManager.instance.registeredFonts;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '自定义字体',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              if (registeredFonts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    '尚未导入自定义字体',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                ),
              ...registeredFonts.map((font) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.text_fields),
                    title: Text(font.familyName),
                    subtitle: Text(
                      '天地玄黄',
                      style: TextStyle(fontFamily: font.familyName),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => ref
                          .read(readerSettingsProvider.notifier)
                          .removeCustomFont(font.familyName),
                    ),
                    onTap: () => ref
                        .read(readerSettingsProvider.notifier)
                        .setFontFamily(font.familyName),
                  )),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.file_upload),
                title: const Text('导入字体'),
                subtitle: const Text('支持 TTF / OTF / TTC 格式'),
                onTap: () async {
                  if (!await ensurePro(context, ref, '导入自定义字体')) return;
                  final result = await FilePicker.pickFiles(
                    type: FileType.custom,
                    allowedExtensions: ['ttf', 'otf', 'ttc'],
                  );
                  if (result == null || result.files.single.path == null) {
                    return;
                  }
                  await ref
                      .read(readerSettingsProvider.notifier)
                      .setCustomFont(result.files.single.path!);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('字体导入成功')));
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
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

  Widget _buildReaderThemeSelector(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    final themes = ReaderTheme.values
        .where((t) => t != ReaderTheme.custom)
        .toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '阅读主题',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: themes.map((t) {
              final isSelected = settings.readerTheme == t;
              return GestureDetector(
                onTap: () => ref
                    .read(readerSettingsProvider.notifier)
                    .setReaderTheme(t),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 64,
                  padding:
                      const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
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
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: _themeBgColor(t),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: _themeTextColor(t).withValues(alpha: 0.2)),
                        ),
                        child: Center(
                          child: Text(
                            'Aa',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _themeTextColor(t),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _themeLabel(t),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 11,
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.normal,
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
    );
  }

  Color _themeBgColor(ReaderTheme t) {
    switch (t) {
      case ReaderTheme.light:
        return Colors.white;
      case ReaderTheme.dark:
        return const Color(0xFF1A1A2E);
      case ReaderTheme.sepia:
        return const Color(0xFFF4ECD8);
      case ReaderTheme.eyeCare:
        return const Color(0xFFE8F0E0);
      case ReaderTheme.classic:
        return const Color(0xFFF5EFD6);
      case ReaderTheme.ink:
        return const Color(0xFF1C1C20);
      case ReaderTheme.warmDark:
        return const Color(0xFF211A14);
      case ReaderTheme.custom:
        return Colors.white;
    }
  }

  Color _themeTextColor(ReaderTheme t) {
    switch (t) {
      case ReaderTheme.light:
        return const Color(0xFF1A1A1A);
      case ReaderTheme.dark:
        return const Color(0xFFCDD6F4);
      case ReaderTheme.sepia:
        return const Color(0xFF5B4636);
      case ReaderTheme.eyeCare:
        return const Color(0xFF3A5A3A);
      case ReaderTheme.classic:
        return const Color(0xFF3E2C1C);
      case ReaderTheme.ink:
        return const Color(0xFFB5C7C9);
      case ReaderTheme.warmDark:
        return const Color(0xFFD4C4A8);
      case ReaderTheme.custom:
        return const Color(0xFF1A1A1A);
    }
  }

  String _themeLabel(ReaderTheme t) {
    switch (t) {
      case ReaderTheme.light:
        return '明亮';
      case ReaderTheme.dark:
        return '暗黑';
      case ReaderTheme.sepia:
        return '羊皮纸';
      case ReaderTheme.eyeCare:
        return '护眼绿';
      case ReaderTheme.classic:
        return '古风';
      case ReaderTheme.ink:
        return '墨韵';
      case ReaderTheme.warmDark:
        return '暖夜';
      case ReaderTheme.custom:
        return '自定义';
    }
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
            const Divider(height: 1, indent: 16, endIndent: 16),
            SwitchListTile(
              secondary: const Icon(Icons.document_scanner),
              title: const Text('自动 OCR 当前页'),
              subtitle: const Text('PDF/图片翻页时自动识别当前页文字，可调字号'),
              value: settings.autoOcrCurrentPage,
              onChanged: (v) async {
                if (v && !await ensurePro(context, ref, 'OCR 识别与重排')) return;
                ref
                    .read(readerSettingsProvider.notifier)
                    .setAutoOcrCurrentPage(v);
              },
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            SwitchListTile(
              secondary: const Icon(Icons.format_color_fill),
              title: const Text('OCR 去水印'),
              subtitle: const Text('识别前对页面二值化，去除浅色水印以提升准确率'),
              value: settings.ocrRemoveWatermark,
              onChanged: (v) async {
                if (v && !await ensurePro(context, ref, 'OCR 识别与重排')) return;
                ref
                    .read(readerSettingsProvider.notifier)
                    .setOcrRemoveWatermark(v);
              },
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
    final engineLabel = settings.ttsEngine ?? l10n.readerTtsSystemDefault;
    final voiceLabel = settings.ttsVoiceName ?? l10n.readerTtsDefaultVoice;
    final rateLabel = '${(settings.ttsSpeechRate * 2).toStringAsFixed(1)}×';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: Column(
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.record_voice_over),
              title: Text(l10n.readerEnableTts),
              subtitle: Text('$engineLabel · $voiceLabel · $rateLabel'),
              value: settings.enableTts,
              onChanged: (v) => ref.read(readerSettingsProvider.notifier).setTtsEnabled(v),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.graphic_eq),
              title: Text(l10n.readerTtsVoice),
              subtitle: Text('$engineLabel · $voiceLabel · $rateLabel'),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () async {
                if (!await ensurePro(context, ref, '语音引擎与音色选择')) return;
                if (context.mounted) context.push('/reader-tts-voice');
              },
            ),
          ],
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
              onChanged: (v) async {
                if (v && !await ensurePro(context, ref, '自动滚屏')) return;
                ref.read(readerSettingsProvider.notifier).setAutoScrollEnabled(v);
              },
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
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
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
              ? theme.colorScheme.primary.withValues(alpha: 0.1)
              : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          border: Border.all(
            color: isSelected
                ? theme.colorScheme.primary
                : theme.colorScheme.outline.withValues(alpha: 0.2),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 20,
              color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
