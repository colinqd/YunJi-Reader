import 'package:flutter/material.dart';

// 古风：宣纸底色，墨色前景，朱砂点缀
final ThemeData classicThemeData = ThemeData(
  useMaterial3: true,
  brightness: Brightness.light,
  colorSchemeSeed: const Color(0xFF8B3A3A),
  scaffoldBackgroundColor: const Color(0xFFF5EFD6),
  appBarTheme: const AppBarTheme(
    centerTitle: false,
    elevation: 0,
    scrolledUnderElevation: 1,
    backgroundColor: Color(0xFFF5EFD6),
    foregroundColor: Color(0xFF3E2C1C),
    titleTextStyle: TextStyle(
      color: Color(0xFF3E2C1C),
      fontSize: 20,
      fontWeight: FontWeight.w600,
    ),
  ),
  cardTheme: CardTheme(
    elevation: 1,
    shadowColor: const Color(0xFF3E2C1C).withValues(alpha: 0.1),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    clipBehavior: Clip.antiAlias,
    color: const Color(0xFFFAF4DF),
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      elevation: 0,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
  ),
  floatingActionButtonTheme: const FloatingActionButtonThemeData(
    elevation: 2,
    shape: CircleBorder(),
    backgroundColor: Color(0xFF8B3A3A),
    foregroundColor: Color(0xFFFAF4DF),
  ),
  bottomNavigationBarTheme: const BottomNavigationBarThemeData(
    elevation: 8,
    type: BottomNavigationBarType.fixed,
    backgroundColor: Color(0xFFFAF4DF),
    selectedItemColor: Color(0xFF8B3A3A),
    unselectedItemColor: Color(0xFFA89478),
  ),
  dividerTheme: const DividerThemeData(
    color: Color(0xFFD6C9A8),
    thickness: 0.5,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: const Color(0xFFFAF4DF),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFD6C9A8)),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFF8B3A3A)),
    ),
  ),
  snackBarTheme: SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    backgroundColor: const Color(0xFF3E2C1C),
    contentTextStyle: const TextStyle(color: Color(0xFFFAF4DF)),
  ),
  tabBarTheme: const TabBarTheme(
    labelColor: Color(0xFF8B3A3A),
    unselectedLabelColor: Color(0xFFA89478),
    indicatorColor: Color(0xFF8B3A3A),
  ),
  dialogTheme: DialogTheme(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    elevation: 4,
    backgroundColor: const Color(0xFFFAF4DF),
  ),
  chipTheme: ChipThemeData(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    side: BorderSide.none,
    backgroundColor: const Color(0xFFEDE3CC),
    selectedColor: const Color(0xFF8B3A3A).withValues(alpha: 0.15),
    labelStyle: const TextStyle(fontSize: 13),
  ),
  progressIndicatorTheme: const ProgressIndicatorThemeData(
    color: Color(0xFF8B3A3A),
  ),
  sliderTheme: const SliderThemeData(
    activeTrackColor: Color(0xFF8B3A3A),
    inactiveTrackColor: Color(0xFFD6C9A8),
    thumbColor: Color(0xFF8B3A3A),
    overlayColor: Color(0x1A8B3A3A),
  ),
);
