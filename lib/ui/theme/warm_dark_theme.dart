import 'package:flutter/material.dart';

// 暖夜：暖色深底，琥珀色点缀，夜间柔和阅读
final ThemeData warmDarkThemeData = ThemeData(
  useMaterial3: true,
  brightness: Brightness.dark,
  colorSchemeSeed: const Color(0xFFD4A574),
  scaffoldBackgroundColor: const Color(0xFF211A14),
  appBarTheme: const AppBarTheme(
    centerTitle: false,
    elevation: 0,
    scrolledUnderElevation: 1,
    backgroundColor: Color(0xFF211A14),
    foregroundColor: Color(0xFFD4C4A8),
    titleTextStyle: TextStyle(
      color: Color(0xFFD4C4A8),
      fontSize: 20,
      fontWeight: FontWeight.w600,
    ),
  ),
  cardTheme: CardTheme(
    elevation: 1,
    shadowColor: Colors.black.withValues(alpha: 0.3),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    clipBehavior: Clip.antiAlias,
    color: const Color(0xFF2E2418),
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
    backgroundColor: Color(0xFFD4A574),
    foregroundColor: Color(0xFF211A14),
  ),
  bottomNavigationBarTheme: const BottomNavigationBarThemeData(
    elevation: 8,
    type: BottomNavigationBarType.fixed,
    backgroundColor: Color(0xFF2E2418),
    selectedItemColor: Color(0xFFD4A574),
    unselectedItemColor: Color(0xFF7A6B54),
  ),
  dividerTheme: const DividerThemeData(
    color: Color(0xFF3A2E20),
    thickness: 0.5,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: const Color(0xFF2E2418),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  ),
  snackBarTheme: SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    backgroundColor: const Color(0xFF3A2E20),
  ),
  tabBarTheme: const TabBarTheme(
    labelColor: Color(0xFFD4A574),
    unselectedLabelColor: Color(0xFF7A6B54),
    indicatorColor: Color(0xFFD4A574),
  ),
  dialogTheme: DialogTheme(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    elevation: 4,
    backgroundColor: const Color(0xFF2E2418),
  ),
  chipTheme: ChipThemeData(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    side: BorderSide.none,
    backgroundColor: const Color(0xFF3A2E20),
    selectedColor: const Color(0xFFD4A574).withValues(alpha: 0.15),
    labelStyle: const TextStyle(fontSize: 13),
  ),
  progressIndicatorTheme: const ProgressIndicatorThemeData(
    color: Color(0xFFD4A574),
  ),
  sliderTheme: const SliderThemeData(
    activeTrackColor: Color(0xFFD4A574),
    inactiveTrackColor: Color(0xFF4A3A2A),
    thumbColor: Color(0xFFD4A574),
    overlayColor: Color(0x1AD4A574),
  ),
);
