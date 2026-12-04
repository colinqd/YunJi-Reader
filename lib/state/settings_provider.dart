import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 应用 locale Provider（默认中文，持久化到 SharedPreferences）
final localeProvider =
    StateNotifierProvider<LocaleNotifier, Locale>(
  (ref) => LocaleNotifier(),
);

class LocaleNotifier extends StateNotifier<Locale> {
  static const _key = 'app_locale';

  LocaleNotifier() : super(const Locale('zh', 'CN')) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_key);
    if (code == null || code.isEmpty) return;
    final parts = code.split('_');
    if (parts.length == 1) {
      state = Locale(parts[0]);
    } else if (parts.length >= 2) {
      state = Locale(parts[0], parts[1]);
    }
  }

  Future<void> set(Locale locale) async {
    state = locale;
    final prefs = await SharedPreferences.getInstance();
    final code = locale.countryCode == null || locale.countryCode!.isEmpty
        ? locale.languageCode
        : '${locale.languageCode}_${locale.countryCode}';
    await prefs.setString(_key, code);
  }
}

/// 自动扫描开关（持久化到 SharedPreferences）
final autoScanEnabledProvider =
    StateNotifierProvider<AutoScanNotifier, bool>(
  (ref) => AutoScanNotifier(),
);

class AutoScanNotifier extends StateNotifier<bool> {
  static const _key = 'auto_scan_enabled';

  AutoScanNotifier() : super(false) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getBool(_key) ?? false;
  }

  Future<void> set(bool value) async {
    state = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
  }
}

/// 每日阅读目标设置
class DailyReadingGoal {
  final int dailyGoalMinutes;
  final int dailyGoalPages;
  final bool goalReminderEnabled;

  const DailyReadingGoal({
    this.dailyGoalMinutes = 30,
    this.dailyGoalPages = 0,
    this.goalReminderEnabled = true,
  });

  DailyReadingGoal copyWith({
    int? dailyGoalMinutes,
    int? dailyGoalPages,
    bool? goalReminderEnabled,
  }) {
    return DailyReadingGoal(
      dailyGoalMinutes: dailyGoalMinutes ?? this.dailyGoalMinutes,
      dailyGoalPages: dailyGoalPages ?? this.dailyGoalPages,
      goalReminderEnabled: goalReminderEnabled ?? this.goalReminderEnabled,
    );
  }
}

/// 阅读目标 Provider(持久化到 SharedPreferences)
final dailyReadingGoalProvider =
    StateNotifierProvider<DailyReadingGoalNotifier, DailyReadingGoal>(
  (ref) => DailyReadingGoalNotifier(),
);

class DailyReadingGoalNotifier extends StateNotifier<DailyReadingGoal> {
  static const _keyMinutes = 'daily_goal_minutes';
  static const _keyPages = 'daily_goal_pages';
  static const _keyReminder = 'daily_goal_reminder_enabled';

  DailyReadingGoalNotifier() : super(const DailyReadingGoal()) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = DailyReadingGoal(
      dailyGoalMinutes: prefs.getInt(_keyMinutes) ?? 30,
      dailyGoalPages: prefs.getInt(_keyPages) ?? 0,
      goalReminderEnabled: prefs.getBool(_keyReminder) ?? true,
    );
  }

  Future<void> setDailyMinutes(int minutes) async {
    state = state.copyWith(dailyGoalMinutes: minutes.clamp(5, 480));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyMinutes, state.dailyGoalMinutes);
  }

  Future<void> setDailyPages(int pages) async {
    state = state.copyWith(dailyGoalPages: pages.clamp(0, 500));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyPages, state.dailyGoalPages);
  }

  Future<void> toggleReminder(bool enabled) async {
    state = state.copyWith(goalReminderEnabled: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyReminder, enabled);
  }
}