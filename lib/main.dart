import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show Intl;
import 'package:logging/logging.dart';

import 'app.dart';
import 'l10n/app_locales.dart';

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

  Logger.root.level = Level.ALL;
  Logger.root.onRecord.listen((record) {
    debugPrint('${record.level.name}: ${record.time}: ${record.message}');
  });

  WidgetsFlutterBinding.ensureInitialized();

  // 默认中文
  final initialLocale = AppLocales.fallback;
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
      child: App(router: router),
    ),
  );
}