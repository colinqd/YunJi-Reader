import 'package:flutter/material.dart';

final ThemeData sepiaThemeData = ThemeData(
  useMaterial3: true,
  brightness: Brightness.light,
  colorSchemeSeed: const Color(0xFF8B6914),
  scaffoldBackgroundColor: const Color(0xFFF4ECD8),
  appBarTheme: const AppBarTheme(
    centerTitle: false,
    elevation: 0,
    scrolledUnderElevation: 1,
    backgroundColor: Color(0xFFF4ECD8),
    foregroundColor: Color(0xFF5B4636),
    titleTextStyle: TextStyle(
      color: Color(0xFF5B4636),
      fontSize: 20,
      fontWeight: FontWeight.w600,
    ),
  ),
  cardTheme: CardTheme(
    elevation: 1,
    shadowColor: const Color(0xFF5B4636).withValues(alpha: 0.1),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    clipBehavior: Clip.antiAlias,
    color: const Color(0xFFFDF8ED),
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
    backgroundColor: Color(0xFF8B6914),
    foregroundColor: Color(0xFFFDF8ED),
  ),
  bottomNavigationBarTheme: const BottomNavigationBarThemeData(
    elevation: 8,
    type: BottomNavigationBarType.fixed,
    backgroundColor: Color(0xFFFDF8ED),
    selectedItemColor: Color(0xFF8B6914),
    unselectedItemColor: Color(0xFFB8A88A),
  ),
  dividerTheme: const DividerThemeData(
    color: Color(0xFFD4C4A8),
    thickness: 0.5,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: const Color(0xFFFDF8ED),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFD4C4A8)),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFF8B6914)),
    ),
  ),
  snackBarTheme: SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    backgroundColor: const Color(0xFF5B4636),
    contentTextStyle: const TextStyle(color: Color(0xFFFDF8ED)),
  ),
  tabBarTheme: const TabBarTheme(
    labelColor: Color(0xFF8B6914),
    unselectedLabelColor: Color(0xFFB8A88A),
    indicatorColor: Color(0xFF8B6914),
  ),
  dialogTheme: DialogTheme(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    elevation: 4,
    backgroundColor: const Color(0xFFFDF8ED),
  ),
  chipTheme: ChipThemeData(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    side: BorderSide.none,
    backgroundColor: const Color(0xFFE8DCC8),
    selectedColor: const Color(0xFF8B6914).withValues(alpha: 0.15),
    labelStyle: const TextStyle(fontSize: 13),
  ),
  progressIndicatorTheme: const ProgressIndicatorThemeData(
    color: Color(0xFF8B6914),
  ),
  sliderTheme: const SliderThemeData(
    activeTrackColor: Color(0xFF8B6914),
    inactiveTrackColor: Color(0xFFD4C4A8),
    thumbColor: Color(0xFF8B6914),
    overlayColor: Color(0x1A8B6914),
  ),
);