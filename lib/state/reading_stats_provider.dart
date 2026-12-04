import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'library_state.dart';
import 'settings_provider.dart';

/// 今日阅读统计
class DailyStats {
  final int totalSeconds;
  final int totalPages;

  const DailyStats({this.totalSeconds = 0, this.totalPages = 0});

  int get totalMinutes => totalSeconds ~/ 60;
}

/// 一周每日统计项
class WeeklyStatItem {
  final DateTime date;
  final int totalSeconds;
  final int totalPages;

  const WeeklyStatItem({
    required this.date,
    this.totalSeconds = 0,
    this.totalPages = 0,
  });

  int get totalMinutes => totalSeconds ~/ 60;
}

/// 总体统计
class OverallStats {
  final int totalReadingSeconds;
  final int totalBooks;
  final int booksRead;
  final int streak;

  const OverallStats({
    this.totalReadingSeconds = 0,
    this.totalBooks = 0,
    this.booksRead = 0,
    this.streak = 0,
  });

  int get totalReadingMinutes => totalReadingSeconds ~/ 60;
  int get totalReadingHours => totalReadingSeconds ~/ 3600;
}

// Invalidate cached aggregates whenever the underlying rows change.
final _statsChangesProvider = StreamProvider.autoDispose.family<int, bool>((ref, includeBooks) async* {
  final db = await ref.watch(dbProvider.future);
  var revision = 0;
  await for (final _ in db.watchReadingStatsChanges(includeBooks: includeBooks)) {
    yield ++revision;
  }
});

final _localDayProvider = Provider.autoDispose<DateTime>((ref) {
  final now = DateTime.now();
  final next = DateTime(now.year, now.month, now.day + 1);
  final timer = Timer(next.difference(now), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return DateTime(now.year, now.month, now.day);
});

/// 今日阅读统计 Provider
final todayStatsProvider = FutureProvider.autoDispose<DailyStats>((ref) async {
  final day = ref.watch(_localDayProvider);
  ref.watch(_statsChangesProvider(false));
  final db = await ref.watch(dbProvider.future);
  final stats = await db.getDailyReadingStats(day);
  return DailyStats(totalSeconds: stats.totalSeconds, totalPages: stats.totalPages);
});

/// 本周统计 Provider(周一开始)
final weeklyStatsProvider = FutureProvider.autoDispose<List<WeeklyStatItem>>((ref) async {
  final day = ref.watch(_localDayProvider);
  ref.watch(_statsChangesProvider(false));
  final db = await ref.watch(dbProvider.future);
  final weekStartDate = DateTime(day.year, day.month, day.day - day.weekday + 1);
  final raw = await db.getWeeklyReadingStats(weekStartDate);
  return raw
      .map((r) => WeeklyStatItem(
            date: r.date,
            totalSeconds: r.totalSeconds,
            totalPages: r.totalPages,
          ))
      .toList();
});

/// 总体统计 Provider
final overallStatsProvider = FutureProvider.autoDispose<OverallStats>((ref) async {
  ref.watch(_localDayProvider);
  ref.watch(_statsChangesProvider(true));
  final db = await ref.watch(dbProvider.future);
  final totalSeconds = await db.getTotalReadingTime();
  final totalBooks = await db.totalBookCount();
  final booksRead = await db.booksReadCount();
  final streak = await db.getReadingStreak();
  return OverallStats(
    totalReadingSeconds: totalSeconds,
    totalBooks: totalBooks,
    booksRead: booksRead,
    streak: streak,
  );
});

/// 阅读连续天数 Provider
final readingStreakProvider = FutureProvider.autoDispose<int>((ref) async {
  final stats = await ref.watch(overallStatsProvider.future);
  return stats.streak;
});

/// 每日目标进度
class DailyGoalProgress {
  final int todayMinutes;
  final int goalMinutes;
  final int todayPages;
  final int goalPages;

  const DailyGoalProgress({
    this.todayMinutes = 0,
    this.goalMinutes = 30,
    this.todayPages = 0,
    this.goalPages = 0,
  });

  bool get isAchieved => (goalMinutes > 0 || goalPages > 0) && ratio >= 1;

  double get ratio {
    final minutes = goalMinutes > 0 ? (todayMinutes / goalMinutes).clamp(0.0, 1.0) : null;
    final pages = goalPages > 0 ? (todayPages / goalPages).clamp(0.0, 1.0) : null;
    if (minutes == null) return pages ?? 0;
    if (pages == null) return minutes;
    return minutes < pages ? minutes : pages;
  }
}

/// 每日目标进度 Provider
final dailyGoalProgressProvider = FutureProvider.autoDispose<DailyGoalProgress>((ref) async {
  final goal = ref.watch(dailyReadingGoalProvider);
  final todayStats = await ref.watch(todayStatsProvider.future);
  final todayMinutes = todayStats.totalMinutes;
  final goalMinutes = goal.dailyGoalMinutes;
  return DailyGoalProgress(
    todayMinutes: todayMinutes,
    goalMinutes: goalMinutes,
    todayPages: todayStats.totalPages,
    goalPages: goal.dailyGoalPages,
  );
});
