import 'package:drift/drift.dart' show Value;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart' show WatchedDirectoriesCompanion;
import '../../core/importer/importer.dart' as importer;
import '../../l10n/app_localizations.dart';
import '../../models/reader_settings.dart';
import '../../state/library_state.dart';
import '../../state/providers.dart';
import '../theme/app_theme.dart';
import '../widgets/theme_switcher.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(readerSettingsProvider);
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final brightness = theme.brightness;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsTitle),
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
          const Divider(height: 1, indent: 16, endIndent: 16),
          _buildSectionHeader(context, theme, l10n.settingsAppearance, Icons.palette),
          const ThemeSwitcher(),
          const SizedBox(height: 8),
          _buildAccentColorSelector(context, theme, ref),
          _buildLanguageSelector(context, theme, ref, locale),
          const Divider(height: 1, indent: 16, endIndent: 16),
          _buildSectionHeader(context, theme, l10n.settingsStorage, Icons.folder),
          _buildWatchedDirectories(context, theme, ref),
          const SizedBox(height: 8),
          _buildAutoScanToggle(context, theme, ref),
          const Divider(height: 1, indent: 16, endIndent: 16),
          _buildSectionHeader(context, theme, l10n.settingsAbout, Icons.info_outline),
          _buildAboutSection(context, theme, brightness),
          const Divider(height: 1, indent: 16, endIndent: 16),
          _buildSectionHeader(context, theme, '数据维护', Icons.build),
          _buildMaintenanceSection(context, ref),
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

  Widget _buildFontSelector(
    BuildContext context,
    ThemeData theme,
    ReaderSettings settings,
    WidgetRef ref,
  ) {
    final l10n = context.l10n;
    final fonts = [
      (l10n.commonUnknown, 'SystemDefault'),
      ('Source Han Serif', 'SourceHanSerif'),
      ('Source Han Sans', 'SourceHanSans'),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: ListTile(
          leading: const Icon(Icons.font_download),
          title: Text(l10n.settingsFontFamily),
          subtitle: Text(settings.fontFamily),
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
                  Text('${l10n.settingsLineHeight} (px)'),
                  Text(
                    '${settings.paragraphSpacing.toInt()}px',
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
                label: '${settings.paragraphSpacing.toInt()}px',
                onChanged: (value) {
                  ref.read(readerSettingsProvider.notifier).updateSettings(
                        settings.copyWith(paragraphSpacing: value),
                      );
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.l10n.settingsFontFamily),
              const SizedBox(height: 12),
              Row(
                children: [
                  _MarginSlider(
                    label: 'T',
                    value: settings.marginTop,
                    onChanged: (v) => ref.read(readerSettingsProvider.notifier).updateSettings(
                          settings.copyWith(marginTop: v),
                        ),
                  ),
                  const SizedBox(width: 8),
                  _MarginSlider(
                    label: 'B',
                    value: settings.marginBottom,
                    onChanged: (v) => ref.read(readerSettingsProvider.notifier).updateSettings(
                          settings.copyWith(marginBottom: v),
                        ),
                  ),
                  const SizedBox(width: 8),
                  _MarginSlider(
                    label: 'L',
                    value: settings.marginLeft,
                    onChanged: (v) => ref.read(readerSettingsProvider.notifier).updateSettings(
                          settings.copyWith(marginLeft: v),
                        ),
                  ),
                  const SizedBox(width: 8),
                  _MarginSlider(
                    label: 'R',
                    value: settings.marginRight,
                    onChanged: (v) => ref.read(readerSettingsProvider.notifier).updateSettings(
                          settings.copyWith(marginRight: v),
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
              Row(
                children: [
                  _ModeChip(
                    icon: Icons.swipe,
                    label: l10n.settingsPageTurnSlide,
                    isSelected: settings.pageMode == PageMode.slide,
                    onTap: () => ref.read(readerSettingsProvider.notifier).setPageMode(PageMode.slide),
                  ),
                  const SizedBox(width: 8),
                  _ModeChip(
                    icon: Icons.view_stream,
                    label: l10n.settingsPageTurnVertical,
                    isSelected: settings.pageMode == PageMode.scroll,
                    onTap: () => ref.read(readerSettingsProvider.notifier).setPageMode(PageMode.scroll),
                  ),
                  const SizedBox(width: 8),
                  _ModeChip(
                    icon: Icons.book,
                    label: l10n.settingsPageTurnCurl,
                    isSelected: settings.pageMode == PageMode.simulation,
                    onTap: () => ref.read(readerSettingsProvider.notifier).setPageMode(PageMode.simulation),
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
                  ref.read(readerSettingsProvider.notifier).updateSettings(
                        settings.copyWith(brightness: value),
                      );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAccentColorSelector(
    BuildContext context,
    ThemeData theme,
    WidgetRef ref,
  ) {
    final currentAccent = ref.watch(accentColorProvider);
    const colors = [
      Color(0xFF4A90D9),
      Color(0xFFE91E63),
      Color(0xFF9C27B0),
      Color(0xFF673AB7),
      Color(0xFF2196F3),
      Color(0xFF009688),
      Color(0xFF8BC34A),
      Color(0xFFFF9800),
      Color(0xFF795548),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.l10n.settingsAccentColor),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: colors.map((color) {
                  final isSelected = currentAccent.value == color.value;
                  return GestureDetector(
                    onTap: () => ref.read(accentColorProvider.notifier).state = color,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color,
                        border: isSelected
                            ? Border.all(color: theme.colorScheme.onSurface, width: 2.5)
                            : null,
                        boxShadow: isSelected
                            ? [BoxShadow(color: color.withOpacity(0.4), blurRadius: 8)]
                            : null,
                      ),
                      child: isSelected
                          ? const Icon(Icons.check, color: Colors.white, size: 18)
                          : null,
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLanguageSelector(
    BuildContext context,
    ThemeData theme,
    WidgetRef ref,
    Locale currentLocale,
  ) {
    final l10n = context.l10n;
    final isZh = currentLocale.languageCode == 'zh';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: ListTile(
          leading: const Icon(Icons.language),
          title: Text(l10n.settingsLanguage),
          subtitle: Text(isZh ? l10n.settingsLanguageChinese : l10n.settingsLanguageEnglish),
          trailing: const Icon(Icons.chevron_right, size: 18),
          onTap: () {
            ref.read(localeProvider.notifier).state =
                isZh ? const Locale('en', 'US') : const Locale('zh', 'CN');
          },
        ),
      ),
    );
  }

  Widget _buildWatchedDirectories(
    BuildContext context,
    ThemeData theme,
    WidgetRef ref,
  ) {
    final directoriesAsync = ref.watch(watchedDirectoriesProvider);
    final l10n = context.l10n;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(l10n.settingsStorage),
                  TextButton.icon(
                    onPressed: () async {
                      final result = await FilePicker.getDirectoryPath(
                        dialogTitle: '选择监视目录',
                      );
                      if (result != null) {
                        final db = ref.read(dbProvider).valueOrNull;
                        if (db != null) {
                          await db.addWatchedDirectory(result);
                          ref.invalidate(watchedDirectoriesProvider);
                        }
                      }
                    },
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(l10n.commonOk),
                  ),
                ],
              ),
              directoriesAsync.when(
                data: (dirs) => dirs.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: Text(
                            l10n.errorLoadLibrary,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface.withOpacity(0.4),
                            ),
                          ),
                        ),
                      )
                    : Column(
                        children: dirs.map((d) => ListTile(
                              dense: true,
                              leading: const Icon(Icons.folder, size: 18),
                              title: Text(d.path, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline, size: 18),
                                onPressed: () async {
                                  final db = ref.read(dbProvider).valueOrNull;
                                  if (db != null) {
                                    await db.removeWatchedDirectory(d.id);
                                    ref.invalidate(watchedDirectoriesProvider);
                                  }
                                },
                              ),
                            )).toList(),
                      ),
                loading: () => const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, __) => const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAutoScanToggle(
    BuildContext context,
    ThemeData theme,
    WidgetRef ref,
  ) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: SwitchListTile(
          secondary: const Icon(Icons.auto_awesome),
          title: Text(l10n.settingsAutoScan),
          subtitle: Text(l10n.settingsAutoScanDesc),
          value: ref.watch(autoScanEnabledProvider),
          onChanged: (value) {
            ref.read(autoScanEnabledProvider.notifier).state = value;
          },
        ),
      ),
    );
  }

  Widget _buildMaintenanceSection(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: ListTile(
          leading: const Icon(Icons.text_fields),
          title: const Text('重新整理书名'),
          subtitle: const Text('重新从文件内主+副书名重建所有书籍名称（用于修正旧数据）'),
          trailing: const Icon(Icons.chevron_right, size: 18),
          onTap: () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('重新整理书名'),
                content: const Text(
                  '将扫描所有已导入的书籍，重新从文件元数据（EPUB/PDF 主+副书名）'
                  '提取书名并更新数据库。\n\n'
                  '文件名仍作为后备方案。\n\n'
                  '此操作不会删除或重命名文件。',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: const Text('开始'),
                  ),
                ],
              ),
            );
            if (confirmed != true) return;
            if (!context.mounted) return;

            // 获取服务
            final service = ref.read(libraryServiceProvider).valueOrNull;
            if (service == null) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('服务尚未就绪，请稍后重试')),
              );
              return;
            }
            final messenger = ScaffoldMessenger.of(context);
            final cancelToken = importer.CancelToken();

            // 立即触发迁移（进度通过 SnackBar 通知）
            messenger.showSnackBar(
              const SnackBar(
                content: Text('开始重新整理书名…'),
                duration: Duration(seconds: 2),
              ),
            );

            final result = await service.rebuildAllBookTitles(
              cancelToken: cancelToken,
            );

            // 刷新 UI 数据
            ref.invalidate(allBooksProvider);
            ref.invalidate(recentBooksProvider);
            ref.invalidate(unclassifiedBooksProvider);
            ref.invalidate(classifiedBookIdsProvider);

            if (!context.mounted) return;
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  '完成: 共 ${result.total} 本，更新 ${result.updated} 本，'
                  '跳过 ${result.skipped} 本，失败 ${result.failed} 本',
                ),
                duration: const Duration(seconds: 4),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildAboutSection(BuildContext context, ThemeData theme, Brightness brightness) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.info_outline),
                title: Text(l10n.settingsVersion),
                trailing: const Text(
                  '1.0.0',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.code),
                title: Text(l10n.settingsOpenSourceLicenses),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () {
                  showLicensePage(
                    context: context,
                    applicationName: l10n.appName,
                    applicationVersion: '1.0.0',
                    applicationLegalese: '\u{a9} 2024 芸笈 Contributors',
                  );
                },
              ),
              const Divider(),
              const SizedBox(height: 8),
              Text(
                '${l10n.appName} - Android e-book reader',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
    return Expanded(
      child: Column(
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
      ),
    );
  }
}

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
    return Expanded(
      child: GestureDetector(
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
            children: [
              Icon(
                icon,
                size: 20,
                color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurface.withOpacity(0.6),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                  color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurface.withOpacity(0.6),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
