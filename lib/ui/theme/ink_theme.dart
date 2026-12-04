import 'package:flutter/material.dart';

// 墨韵：深墨色底，青灰前景，中式暗色调
final ThemeData inkThemeData = ThemeData(
  useMaterial3: true,
  brightness: Brightness.dark,
  colorSchemeSeed: const Color(0xFF6B8E9E),
  scaffoldBackgroundColor: const Color(0xFF1C1C20),
  appBarTheme: const AppBarTheme(
    centerTitle: false,
    elevation: 0,
    scrolledUnderElevation: 1,
    backgroundColor: Color(0xFF1C1C20),
    foregroundColor: Color(0xFFB5C7C9),
    titleTextStyle: TextStyle(
      color: Color(0xFFB5C7C9),
      fontSize: 20,
      fontWeight: FontWeight.w600,
    ),
  ),
  cardTheme: CardTheme(
    elevation: 1,
    shadowColor: Colors.black.withValues(alpha: 0.3),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    clipBehavior: Clip.antiAlias,
    color: const Color(0xFF26262C),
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
    backgroundColor: Color(0xFF6B8E9E),
    foregroundColor: Color(0xFF1C1C20),
  ),
  bottomNavigationBarTheme: const BottomNavigationBarThemeData(
    elevation: 8,
    type: BottomNavigationBarType.fixed,
    backgroundColor: Color(0xFF26262C),
    selectedItemColor: Color(0xFF6B8E9E),
    unselectedItemColor: Color(0xFF5A6A6E),
  ),
  dividerTheme: const DividerThemeData(
    color: Color(0xFF333339),
    thickness: 0.5,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: const Color(0xFF26262C),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  ),
  snackBarTheme: SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    backgroundColor: const Color(0xFF333339),
  ),
  tabBarTheme: const TabBarTheme(
    labelColor: Color(0xFF6B8E9E),
    unselectedLabelColor: Color(0xFF5A6A6E),
    indicatorColor: Color(0xFF6B8E9E),
  ),
  dialogTheme: DialogTheme(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    elevation: 4,
    backgroundColor: const Color(0xFF26262C),
  ),
  chipTheme: ChipThemeData(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    side: BorderSide.none,
    backgroundColor: const Color(0xFF333339),
    selectedColor: const Color(0xFF6B8E9E).withValues(alpha: 0.15),
    labelStyle: const TextStyle(fontSize: 13),
  ),
  progressIndicatorTheme: const ProgressIndicatorThemeData(
    color: Color(0xFF6B8E9E),
  ),
  sliderTheme: const SliderThemeData(
    activeTrackColor: Color(0xFF6B8E9E),
    inactiveTrackColor: Color(0xFF3A3A40),
    thumbColor: Color(0xFF6B8E9E),
    overlayColor: Color(0x1A6B8E9E),
  ),
);
