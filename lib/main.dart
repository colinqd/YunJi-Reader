import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show Intl;
import 'package:logging/logging.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/backup/backup_service.dart';
import 'core/license/license_service.dart';
import 'core/reader/font_manager.dart';
import 'l10n/app_locales.dart';
import 'state/library_state.dart';

void main() async {
  // 自定义全局 ErrorWidget，避免在 release 模式下出现大段黄色异常堆叠
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Container(
      color: const Color(0xFFFFF8E1),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 40),
          const SizedBox(height: 8),
          const Text('界面渲染异常', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            kDebugMode
                ? details.exceptionAsString()
                : '请尝试重启应用或重新进入此页面',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  };

  // 日志仅在 debug 模式下输出；release 模式下禁用以避免 I/O 开销拖慢启动
  if (kDebugMode) {
    Logger.root.level = Level.ALL;
    Logger.root.onRecord.listen((record) {
      debugPrint('${record.level.name}: ${record.time}: ${record.message}');
    });
  } else {
    Logger.root.level = Level.OFF;
  }

  WidgetsFlutterBinding.ensureInitialized();

  String? restoreNotice;
  late final SharedPreferences prefs;
  try {
    // 必须先处理备份，随后才能初始化书库以及设置消费者。
    restoreNotice = await BackupService.instance.initializeAtStartup();
    prefs = await SharedPreferences.getInstance();
  } catch (error, stack) {
    Logger('startup').severe('初始化书库数据失败', error, stack);
    runApp(const MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('无法安全打开书库。请关闭其他应用窗口、检查可用存储空间后重新启动。请勿清除应用数据。'),
          ),
        ),
      ),
    ));
    return;
  }

  // 恢复已导入的自定义字体（非阻塞：不延迟首帧渲染，后台完成后自动触发重绘）
  FontManager.instance.restoreFonts();

  // 默认中文
  const initialLocale = AppLocales.fallback;
  Intl.defaultLocale = initialLocale.toLanguageTag();

  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  // 确保系统UI不遮挡内容
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ),
  );

  // 允许文本缩放但限制最大值，避免UI溢出
  // （在 MaterialApp.builder 中通过 MediaQuery 处理）

  final router = buildRouter();

  runApp(
    ProviderScope(
      overrides: [
        readerSettingsProvider.overrideWith(
          (ref) => ReaderSettingsNotifier(preferences: prefs),
        ),
        proUnlockedProvider.overrideWith(
          (ref) => LicenseService.isUnlocked(prefs),
        ),
      ],
      child: App(router: router),
    ),
  );

  if (restoreNotice != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = router.routerDelegate.navigatorKey.currentContext;
      if (context == null) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(restoreNotice!)),
      );
    });
  }
}