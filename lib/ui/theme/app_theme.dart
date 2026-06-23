import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'light_theme.dart';
import 'dark_theme.dart';
import 'sepia_theme.dart';

enum AppThemeMode { light, dark, sepia }

final appThemeModeProvider = StateProvider<AppThemeMode>((ref) => AppThemeMode.light);

final accentColorProvider = StateProvider<Color>((ref) => const Color(0xFF4A90D9));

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