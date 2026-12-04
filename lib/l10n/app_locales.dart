/// 应用支持的 locale 列表。
library;
import 'dart:ui';

class AppLocales {
  static const zhCN = Locale('zh', 'CN');
  static const enUS = Locale('en', 'US');

  static const supported = <Locale>[zhCN, enUS];

  /// 默认 locale（中文）。
  static const Locale fallback = zhCN;

  /// 把任意 Locale 规范化到 supported，未识别则返回 fallback。
  static Locale resolve(Locale? locale) {
    if (locale == null) return fallback;
    for (final l in supported) {
      if (l.languageCode == locale.languageCode) return l;
    }
    return fallback;
  }
}
