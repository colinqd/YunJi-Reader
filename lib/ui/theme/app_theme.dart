import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'light_theme.dart';
import 'dark_theme.dart';
import 'sepia_theme.dart';
import 'eye_care_theme.dart';
import 'classic_theme.dart';
import 'ink_theme.dart';
import 'warm_dark_theme.dart';

// 主题枚举顺序即持久化索引，新增主题必须追加到末尾
enum AppThemeMode { light, dark, sepia, eyeCare, classic, ink, warmDark }

// 应用主题模式：写入 SharedPreferences，重启后恢复
final appThemeModeProvider =
    StateNotifierProvider<AppThemeModeNotifier, AppThemeMode>(
  (ref) => AppThemeModeNotifier(),
);

class AppThemeModeNotifier extends StateNotifier<AppThemeMode> {
  static const _key = 'app_theme_mode';

  AppThemeModeNotifier() : super(AppThemeMode.light) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final index = prefs.getInt(_key) ?? 0;
    if (index < 0 || index >= AppThemeMode.values.length) return;
    state = AppThemeMode.values[index];
  }

  Future<void> set(AppThemeMode mode) async {
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key, mode.index);
  }
}

// 主题强调色：写入 SharedPreferences
final accentColorProvider =
    StateNotifierProvider<AccentColorNotifier, Color>(
  (ref) => AccentColorNotifier(),
);

class AccentColorNotifier extends StateNotifier<Color> {
  static const _key = 'app_accent_color';
  static const _defaultColor = Color(0xFF4A90D9);

  AccentColorNotifier() : super(_defaultColor) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getInt(_key);
    if (value != null) {
      state = Color(value);
    }
  }

  Future<void> set(Color color) async {
    state = color;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key, color.toARGB32());
  }
}

class AppTheme {
  AppTheme._();

  static ThemeData get light => lightThemeData;
  static ThemeData get dark => darkThemeData;
  static ThemeData get sepia => sepiaThemeData;
  static ThemeData get eyeCare => eyeCareThemeData;
  static ThemeData get classic => classicThemeData;
  static ThemeData get ink => inkThemeData;
  static ThemeData get warmDark => warmDarkThemeData;

  static ThemeData getTheme(AppThemeMode mode) {
    switch (mode) {
      case AppThemeMode.light:
        return light;
      case AppThemeMode.dark:
        return dark;
      case AppThemeMode.sepia:
        return sepia;
      case AppThemeMode.eyeCare:
        return eyeCare;
      case AppThemeMode.classic:
        return classic;
      case AppThemeMode.ink:
        return ink;
      case AppThemeMode.warmDark:
        return warmDark;
    }
  }

  /// 判断主题是否为暗色模式
  static bool isDark(AppThemeMode mode) {
    switch (mode) {
      case AppThemeMode.light:
      case AppThemeMode.sepia:
      case AppThemeMode.eyeCare:
      case AppThemeMode.classic:
        return false;
      case AppThemeMode.dark:
      case AppThemeMode.ink:
      case AppThemeMode.warmDark:
        return true;
    }
  }

  static ColorScheme lightColorScheme(Color accent) {
    return ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.light,
    );
  }

  static ColorScheme darkColorScheme(Color accent) {
    return ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.dark,
    );
  }

  static Map<String, String> readerCssVariables(AppThemeMode mode) {
    switch (mode) {
      case AppThemeMode.light:
        return {
          '--bg-color': '#FFFFFF',
          '--text-color': '#1A1A1A',
          '--link-color': '#4A90D9',
          '--selection-bg': '#B4D5FE',
          '--selection-text': '#1A1A1A',
        };
      case AppThemeMode.dark:
        return {
          '--bg-color': '#1E1E2E',
          '--text-color': '#CDD6F4',
          '--link-color': '#89B4FA',
          '--selection-bg': '#45475A',
          '--selection-text': '#CDD6F4',
        };
      case AppThemeMode.sepia:
        return {
          '--bg-color': '#F4ECD8',
          '--text-color': '#5B4636',
          '--link-color': '#8B6914',
          '--selection-bg': '#D4C4A8',
          '--selection-text': '#5B4636',
        };
      case AppThemeMode.eyeCare:
        return {
          '--bg-color': '#E8F0E0',
          '--text-color': '#3A5A3A',
          '--link-color': '#4CAF50',
          '--selection-bg': '#C8DCC0',
          '--selection-text': '#3A5A3A',
        };
      case AppThemeMode.classic:
        return {
          '--bg-color': '#F5EFD6',
          '--text-color': '#3E2C1C',
          '--link-color': '#8B3A3A',
          '--selection-bg': '#D6C9A8',
          '--selection-text': '#3E2C1C',
        };
      case AppThemeMode.ink:
        return {
          '--bg-color': '#1C1C20',
          '--text-color': '#B5C7C9',
          '--link-color': '#6B8E9E',
          '--selection-bg': '#333339',
          '--selection-text': '#B5C7C9',
        };
      case AppThemeMode.warmDark:
        return {
          '--bg-color': '#211A14',
          '--text-color': '#D4C4A8',
          '--link-color': '#D4A574',
          '--selection-bg': '#3A2E20',
          '--selection-text': '#D4C4A8',
        };
    }
  }
}
