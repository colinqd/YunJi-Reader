import 'package:flutter/material.dart';

final ThemeData lightThemeData = ThemeData(
  useMaterial3: true,
  brightness: Brightness.light,
  colorSchemeSeed: const Color(0xFF4A90D9),
  scaffoldBackgroundColor: const Color(0xFFF5F5F5),
  appBarTheme: const AppBarTheme(
    centerTitle: false,
    elevation: 0,
    scrolledUnderElevation: 1,
    backgroundColor: Color(0xFFF5F5F5),
    foregroundColor: Color(0xFF1A1A1A),
    titleTextStyle: TextStyle(
      color: Color(0xFF1A1A1A),
      fontSize: 20,
      fontWeight: FontWeight.w600,
    ),
  ),
  cardTheme: CardTheme(
    elevation: 1,
    shadowColor: Colors.black.withValues(alpha: 0.08),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    clipBehavior: Clip.antiAlias,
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
  ),
  bottomNavigationBarTheme: const BottomNavigationBarThemeData(
    elevation: 8,
    type: BottomNavigationBarType.fixed,
    selectedItemColor: Color(0xFF4A90D9),
    unselectedItemColor: Color(0xFF9E9E9E),
  ),
  dividerTheme: const DividerThemeData(
    color: Color(0xFFE0E0E0),
    thickness: 0.5,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: const Color(0xFFF0F0F0),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  ),
  snackBarTheme: SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
  ),
  tabBarTheme: const TabBarTheme(
    labelColor: Color(0xFF4A90D9),
    unselectedLabelColor: Color(0xFF9E9E9E),
    indicatorColor: Color(0xFF4A90D9),
  ),
  dialogTheme: DialogTheme(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    elevation: 4,
  ),
  chipTheme: ChipThemeData(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    side: BorderSide.none,
    backgroundColor: const Color(0xFFF0F0F0),
    selectedColor: const Color(0xFF4A90D9).withValues(alpha: 0.15),
    labelStyle: const TextStyle(fontSize: 13),
  ),
  progressIndicatorTheme: const ProgressIndicatorThemeData(
    color: Color(0xFF4A90D9),
  ),
  sliderTheme: const SliderThemeData(
    activeTrackColor: Color(0xFF4A90D9),
    inactiveTrackColor: Color(0xFFE0E0E0),
    thumbColor: Color(0xFF4A90D9),
    overlayColor: Color(0x1A4A90D9),
  ),
);