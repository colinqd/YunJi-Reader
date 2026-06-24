import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'light_theme.dart';
import 'dark_theme.dart';
import 'sepia_theme.dart';

enum AppThemeMode { light, dark, sepia }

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
    await prefs.setInt(_key, color.value);
  }
}

class AppTheme {
  AppTheme._();

  static ThemeData get light => lightThemeData;
  static ThemeData get dark => darkThemeData;
  static ThemeData get sepia => sepiaThemeData;

  static ThemeData getTheme(AppThemeMode mode) {
    switch (mode) {
      case AppThemeMode.light:
        return light;
      case AppThemeMode.dark:
        return dark;
      case AppThemeMode.sepia:
        return sepia;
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
    }
  }
}