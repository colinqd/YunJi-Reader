import 'package:flutter/material.dart';

// 护眼绿：浅绿底色，柔和豆沙绿前景
final ThemeData eyeCareThemeData = ThemeData(
  useMaterial3: true,
  brightness: Brightness.light,
  colorSchemeSeed: const Color(0xFF4CAF50),
  scaffoldBackgroundColor: const Color(0xFFE8F0E0),
  appBarTheme: const AppBarTheme(
    centerTitle: false,
    elevation: 0,
    scrolledUnderElevation: 1,
    backgroundColor: Color(0xFFE8F0E0),
    foregroundColor: Color(0xFF3A5A3A),
    titleTextStyle: TextStyle(
      color: Color(0xFF3A5A3A),
      fontSize: 20,
      fontWeight: FontWeight.w600,
    ),
  ),
  cardTheme: CardTheme(
    elevation: 1,
    shadowColor: const Color(0xFF3A5A3A).withValues(alpha: 0.1),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    clipBehavior: Clip.antiAlias,
    color: const Color(0xFFF2F8EC),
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
    backgroundColor: Color(0xFF4CAF50),
    foregroundColor: Colors.white,
  ),
  bottomNavigationBarTheme: const BottomNavigationBarThemeData(
    elevation: 8,
    type: BottomNavigationBarType.fixed,
    backgroundColor: Color(0xFFF2F8EC),
    selectedItemColor: Color(0xFF2E7D32),
    unselectedItemColor: Color(0xFF8CB088),
  ),
  dividerTheme: const DividerThemeData(
    color: Color(0xFFC8DCC0),
    thickness: 0.5,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: const Color(0xFFF2F8EC),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFC8DCC0)),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFF4CAF50)),
    ),
  ),
  snackBarTheme: SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    backgroundColor: const Color(0xFF3A5A3A),
    contentTextStyle: const TextStyle(color: Color(0xFFF2F8EC)),
  ),
  tabBarTheme: const TabBarTheme(
    labelColor: Color(0xFF2E7D32),
    unselectedLabelColor: Color(0xFF8CB088),
    indicatorColor: Color(0xFF4CAF50),
  ),
  dialogTheme: DialogTheme(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    elevation: 4,
    backgroundColor: const Color(0xFFF2F8EC),
  ),
  chipTheme: ChipThemeData(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    side: BorderSide.none,
    backgroundColor: const Color(0xFFDCEAD4),
    selectedColor: const Color(0xFF4CAF50).withValues(alpha: 0.15),
    labelStyle: const TextStyle(fontSize: 13),
  ),
  progressIndicatorTheme: const ProgressIndicatorThemeData(
    color: Color(0xFF4CAF50),
  ),
  sliderTheme: const SliderThemeData(
    activeTrackColor: Color(0xFF4CAF50),
    inactiveTrackColor: Color(0xFFC8DCC0),
    thumbColor: Color(0xFF4CAF50),
    overlayColor: Color(0x1A4CAF50),
  ),
);
