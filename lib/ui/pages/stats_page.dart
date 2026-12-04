import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/book.dart';
import '../../state/library_state.dart';
import '../../state/reading_stats_provider.dart';

String _formatDuration(int seconds) {
  if (seconds < 60) return '$seconds秒';
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  if (hours > 0) return '$hours小时$minutes分钟';
  return '$minutes分钟';
}

class StatsPage extends ConsumerWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todayAsync = ref.watch(todayStatsProvider);
    final weeklyAsync = ref.watch(weeklyStatsProvider);
    final overallAsync = ref.watch(overallStatsProvider);
    final goalAsync = ref.watch(dailyGoalProgressProvider);
    final booksAsync = ref.watch(allBooksProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('阅读统计')),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _buildTodayCard(context, todayAsync, goalAsync, overallAsync),
          ),
          SliverToBoxAdapter(
            child: _buildWeeklyChart(context, weeklyAsync),
          ),
          SliverToBoxAdapter(
            child: _buildOverviewCard(context, overallAsync),
          ),
          SliverToBoxAdapter(
            child: _buildRecentBooksHeader(context),
          ),
          _buildRecentBooksSliver(context, booksAsync),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  // ============================================================
  // 今日阅读卡片
  // ============================================================
  Widget _buildTodayCard(
    BuildContext context,
    AsyncValue<DailyStats> todayAsync,
    AsyncValue<DailyGoalProgress> goalAsync,
    AsyncValue<OverallStats> overallAsync,
  ) {
    final theme = Theme.of(context);
    final today = todayAsync.valueOrNull;
    final goal = goalAsync.valueOrNull;
    final streak = overallAsync.valueOrNull?.streak ?? 0;

    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('今日阅读', style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        today != null
                            ? _formatDuration(today.totalSeconds)
                            : '--',
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '今日阅读页数：${today?.totalPages ?? '--'}',
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '连续$streak天',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                _buildGoalRing(context, goal),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGoalRing(BuildContext context, DailyGoalProgress? goal) {
    final theme = Theme.of(context);
    if (goal == null) {
      return const SizedBox(
        width: 56,
        height: 56,
        child: Center(child: CircularProgressIndicator(strokeWidth: 4)),
      );
    }
    final achieved = goal.isAchieved;
    final color = achieved ? Colors.green : theme.colorScheme.primary;

    return Column(
      children: [
        SizedBox(
          width: 56,
          height: 56,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CircularProgressIndicator(
                value: goal.ratio,
                strokeWidth: 4,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
              if (achieved)
                const Icon(Icons.check, color: Colors.green, size: 28)
              else
                Text(
                  '${(goal.ratio * 100).toInt()}%',
                  style: theme.textTheme.labelSmall,
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          [
            if (goal.goalMinutes > 0) '${goal.todayMinutes}/${goal.goalMinutes}分钟',
            if (goal.goalPages > 0) '${goal.todayPages}/${goal.goalPages}页',
            if (goal.goalMinutes <= 0 && goal.goalPages <= 0) '未设置目标',
          ].join(' · '),
          style: theme.textTheme.labelSmall,
        ),
      ],
    );
  }

  // ============================================================
  // 本周柱状图
  // ============================================================
  Widget _buildWeeklyChart(
    BuildContext context,
    AsyncValue<List<WeeklyStatItem>> weeklyAsync,
  ) {
    final theme = Theme.of(context);
    const weekLabels = ['一', '二', '三', '四', '五', '六', '日'];

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('本周阅读', style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            weeklyAsync.when(
              data: (items) {
                // 按星期对齐（weekday: 1=周一 ... 7=周日）
                final byWeekday = <int, WeeklyStatItem>{};
                for (final item in items) {
                  byWeekday[item.date.weekday] = item;
                }
                final maxSeconds = items.isEmpty
                    ? 0
                    : items
                        .map((e) => e.totalSeconds)
                        .reduce((a, b) => a > b ? a : b);

                return SizedBox(
                  height: 180,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (int i = 1; i <= 7; i++)
                        Expanded(
                          child: _buildBar(
                            context,
                            minutes: byWeekday[i]?.totalMinutes ?? 0,
                            seconds: byWeekday[i]?.totalSeconds ?? 0,
                            maxSeconds: maxSeconds,
                            label: weekLabels[i - 1],
                          ),
                        ),
                    ],
                  ),
                );
              },
              loading: () => const SizedBox(
                height: 180,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => SizedBox(
                height: 180,
                child: Center(child: Text('加载失败: $e')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBar(
    BuildContext context, {
    required int minutes,
    required int seconds,
    required int maxSeconds,
    required String label,
  }) {
    final theme = Theme.of(context);
    const maxHeight = 120.0;
    final height = maxSeconds == 0
        ? 0.0
        : (seconds / maxSeconds) * maxHeight;

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(
          '$minutes',
          style: theme.textTheme.labelSmall,
        ),
        const SizedBox(height: 4),
        Container(
          width: 16,
          height: height > 0 ? height : 2,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }

  // ============================================================
  // 统计概览
  // ============================================================
  Widget _buildOverviewCard(
    BuildContext context,
    AsyncValue<OverallStats> overallAsync,
  ) {
    final theme = Theme.of(context);
    final stats = overallAsync.valueOrNull;

    final totalReading = stats?.totalReadingSeconds ?? 0;
    final totalBooks = stats?.totalBooks ?? 0;
    final booksRead = stats?.booksRead ?? 0;
    final streak = stats?.streak ?? 0;

    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('统计概览', style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildStatItem(
                    context,
                    title: '总阅读时长',
                    value: _formatDuration(totalReading),
                  ),
                ),
                Expanded(
                  child: _buildStatItem(
                    context,
                    title: '书架总数',
                    value: '$totalBooks',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildStatItem(
                    context,
                    title: '已读书数',
                    value: '$booksRead',
                  ),
                ),
                Expanded(
                  child: _buildStatItem(
                    context,
                    title: '连续阅读',
                    value: '$streak天',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(
    BuildContext context, {
    required String title,
    required String value,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: 4),
        Text(title, style: theme.textTheme.bodySmall),
      ],
    );
  }

  // ============================================================
  // 最近阅读书籍
  // ============================================================
  Widget _buildRecentBooksHeader(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text('最近阅读', style: theme.textTheme.titleMedium),
    );
  }

  Widget _buildRecentBooksSliver(
    BuildContext context,
    AsyncValue<List<BookUiModel>> booksAsync,
  ) {
    return booksAsync.when(
      data: (books) {
        final recent = List<BookUiModel>.from(books)
          ..sort((a, b) {
            final aTime = a.lastReadAt;
            final bTime = b.lastReadAt;
            if (aTime == null && bTime == null) return 0;
            if (aTime == null) return 1;
            if (bTime == null) return -1;
            return bTime.compareTo(aTime);
          });
        final top = recent.take(5).toList();
        if (top.isEmpty) {
          return const SliverToBoxAdapter(
            child: ListTile(title: Text('暂无阅读记录')),
          );
        }
        return SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final book = top[index];
              return ListTile(
                title: Text(book.title),
                subtitle: Text(book.lastReadAt != null
                    ? _formatLastRead(book.lastReadAt!)
                    : '未阅读'),
                leading: const Icon(Icons.menu_book_outlined),
              );
            },
            childCount: top.length,
          ),
        );
      },
      loading: () => const SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: CircularProgressIndicator(),
          ),
        ),
      ),
      error: (e, _) => SliverToBoxAdapter(
        child: ListTile(title: Text('加载失败: $e')),
      ),
    );
  }

  String _formatLastRead(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes}分钟前';
    if (diff.inDays < 1) return '${diff.inHours}小时前';
    if (diff.inDays < 30) return '${diff.inDays}天前';
    return '${time.year}-${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')}';
  }
}
