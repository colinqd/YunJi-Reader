import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException, SystemNavigator;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/backup/backup_service.dart';
import '../../core/importer/importer.dart' as importer;
import '../../core/platform/platform_path.dart';
import '../../l10n/app_localizations.dart';
import '../../state/providers.dart';
import '../theme/app_theme.dart';
import '../widgets/pro_unlock.dart';
import '../widgets/theme_switcher.dart';
import '../widgets/update_prompt.dart';

Future<String?> _pickWatchedDirectory(BuildContext context) async {
  if (Theme.of(context).platform == TargetPlatform.android) {
    try {
      return await const MethodChannel('com.example.yunji/saf')
          .invokeMethod<String>('pickDirectory');
    } on MissingPluginException {
      // 测试或其他未注册 SAF 通道的环境回退到文件选择器。
    } on PlatformException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('无法打开文件夹：${e.message ?? e.code}')),
        );
      }
      return null;
    }
  }
  return FilePicker.getDirectoryPath(dialogTitle: '选择监视目录');
}

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final brightness = theme.brightness;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsTitle),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: '返回书架',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
        ),
        actions: [
          FilledButton.tonalIcon(
            onPressed: () {
              // 所有设置项已通过各自 Notifier.set() 即时持久化，
              // 此处仅做保存确认提示。
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    content: Text('设置已保存'),
                    duration: Duration(seconds: 1),
                  ),
                );
            },
            icon: const Icon(Icons.save, size: 18),
            label: const Text('保存'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _buildSectionHeader(context, theme, l10n.settingsAppearance, Icons.palette),
          const ThemeSwitcher(),
          const SizedBox(height: 8),
          _buildAccentColorSelector(context, theme, ref),
          _buildLanguageSelector(context, theme, ref, locale),
          const Divider(height: 1, indent: 16, endIndent: 16),
          _buildSectionHeader(context, theme, '阅读目标', Icons.flag),
          _buildReadingGoalSection(context, theme, ref),
          ListTile(
            leading: const Icon(Icons.bar_chart),
            title: const Text('阅读统计'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/stats'),
          ),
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
          const Divider(height: 1, indent: 16, endIndent: 16),
          _buildSectionHeader(context, theme, '数据备份', Icons.backup),
          _buildBackupSection(context, theme, ref),
          const Divider(height: 1, indent: 16, endIndent: 16),
          _buildSectionHeader(context, theme, '支持与解锁', Icons.workspace_premium),
          _buildSupportSection(context, theme, ref),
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

  Widget _buildReadingGoalSection(
    BuildContext context,
    ThemeData theme,
    WidgetRef ref,
  ) {
    final goal = ref.watch(dailyReadingGoalProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '阅读目标',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Text('每日目标'),
                  const Spacer(),
                  Text('${goal.dailyGoalMinutes} 分钟'),
                ],
              ),
              Slider(
                value: goal.dailyGoalMinutes.toDouble(),
                min: 10,
                max: 240,
                divisions: 46,
                label: '${goal.dailyGoalMinutes}分钟',
                onChanged: (v) => ref
                    .read(dailyReadingGoalProvider.notifier)
                    .setDailyMinutes(v.toInt()),
              ),
              Row(
                children: [
                  const Text('每日页数目标'),
                  const Spacer(),
                  Text(goal.dailyGoalPages == 0
                      ? '不限制'
                      : '${goal.dailyGoalPages} 页'),
                ],
              ),
              Slider(
                value: goal.dailyGoalPages.toDouble(),
                min: 0,
                max: 200,
                divisions: 20,
                label: goal.dailyGoalPages == 0
                    ? '不限制'
                    : '${goal.dailyGoalPages}页',
                onChanged: (v) => ref
                    .read(dailyReadingGoalProvider.notifier)
                    .setDailyPages(v.toInt()),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('目标提醒'),
                value: goal.goalReminderEnabled,
                onChanged: (v) => ref
                    .read(dailyReadingGoalProvider.notifier)
                    .toggleReminder(v),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBackupSection(
    BuildContext context,
    ThemeData theme,
    WidgetRef ref,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '数据备份',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.file_upload),
                title: const Text('导出备份'),
                subtitle: const Text('包含书库记录和应用设置，不包含书籍正文、缓存、自定义字体文件或文件访问授权。'),
                onTap: () async {
                  if (!await ensurePro(context, ref, '书库备份与恢复')) return;
                  try {
                    final result = await BackupService.instance.exportBackup();
                    if (!context.mounted) return;
                    final message = result.copiedPath != null
                        ? '备份已保存: ${result.copiedPath}'
                        : result.copyError != null
                            ? '备份已保存到应用目录（另存失败: ${result.copyError}）\n${result.localPath}'
                            : '已取消另存，备份保留在应用目录:\n${result.localPath}';
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(message)));
                  } catch (e, st) {
                    // 保留堆栈到日志，便于在真机上定位插件/文件系统错误。
                    debugPrint('导出备份失败: $e');
                    debugPrintStack(stackTrace: st);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('导出失败: $e')));
                    }
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.file_download),
                title: const Text('导入备份'),
                subtitle: const Text('下次启动时替换书库记录和应用设置。换设备后可能需要重新授权文件访问。'),
                onTap: () async {
                  if (!await ensurePro(context, ref, '书库备份与恢复')) return;
                  if (!context.mounted) return;
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('导入备份？'),
                      content: const Text('备份会在下次完整启动时替换当前书库记录和应用设置；重启前的更改也会被替换。建议先导出当前备份。'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          child: const Text('选择备份'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed != true || !context.mounted) return;
                  try {
                    final result = await FilePicker.pickFiles(
                      type: FileType.custom,
                      allowedExtensions: ['zip'],
                    );
                    final path = result?.files.single.path;
                    if (path == null) return;
                    await BackupService.instance.stageRestore(path);
                    if (context.mounted) {
                      showDialog<void>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('备份已暂存'),
                          content: const Text('当前数据未修改。请完全退出并重新启动应用以执行恢复。'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              child: const Text('稍后'),
                            ),
                            TextButton(
                              onPressed: () {
                                Navigator.of(ctx).pop();
                                SystemNavigator.pop();
                              },
                              child: const Text('退出应用'),
                            ),
                          ],
                        ),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('导入失败: $e')));
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSupportSection(
    BuildContext context,
    ThemeData theme,
    WidgetRef ref,
  ) {
    final unlocked = ref.watch(proUnlockedProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        child: Column(
          children: [
            ListTile(
              leading: Icon(unlocked ? Icons.verified : Icons.lock_open),
              title: Text(unlocked ? 'Pro 已解锁' : '解锁全部功能'),
              subtitle: Text(
                unlocked ? '感谢支持，全部功能已开放' : '一次购买，永久使用（2 元）',
              ),
              trailing:
                  unlocked ? null : const Icon(Icons.chevron_right, size: 18),
              onTap: unlocked ? null : () => activatePro(context, ref),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.system_update),
              title: const Text('检查更新'),
              subtitle: const Text('从 GitHub 获取最新版本'),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () => checkForUpdates(context),
            ),
          ],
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
                  final isSelected = currentAccent.toARGB32() == color.toARGB32();
                  return GestureDetector(
                    onTap: () => ref.read(accentColorProvider.notifier).set(color),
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
                            ? [BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 8)]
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
            ref.read(localeProvider.notifier).set(
                isZh ? const Locale('en', 'US') : const Locale('zh', 'CN'));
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
                  const Text('监视目录'),
                  TextButton.icon(
                    onPressed: () async {
                      final result = await _pickWatchedDirectory(context);
                      if (result != null) {
                        final db = ref.read(dbProvider).valueOrNull;
                        if (db != null) {
                          await db.addWatchedDirectory(result);
                          ref.invalidate(watchedDirectoriesProvider);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('已添加监视目录，「开始扫描」将只扫描这些目录')),
                            );
                          }
                        }
                      }
                    },
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('添加目录'),
                  ),
                ],
              ),
              directoriesAsync.when(
                data: (dirs) => dirs.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: Text(
                            l10n.settingsNoWatchedDirectory,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                            ),
                          ),
                        ),
                      )
                    : Column(
                        children: dirs.map((d) => ListTile(
                              dense: true,
                              leading: const Icon(Icons.folder, size: 18),
                              title: Text(PlatformPath.directoryName(d.path), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                              subtitle: Text(d.path, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10)),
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
            ref.read(autoScanEnabledProvider.notifier).set(value);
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
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}