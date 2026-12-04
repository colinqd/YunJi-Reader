import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:responsive_framework/responsive_framework.dart';

import 'l10n/app_localizations.dart';
import 'l10n/app_locales.dart';
import 'state/reading_stats_provider.dart';
import 'ui/pages/book_detail_page.dart';
import 'ui/pages/bookshelf_page.dart';
import 'ui/pages/reader_page.dart';
import 'ui/pages/reader_settings_page.dart';
import 'ui/pages/search_page.dart';
import 'ui/pages/settings_page.dart';
import 'ui/pages/stats_page.dart';
import 'ui/theme/app_theme.dart';
import 'state/providers.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

GoRouter buildRouter() {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const BookshelfPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/search',
                builder: (context, state) => const SearchPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => const SettingsPage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/reader/:bookId',
        builder: (context, state) {
          final bookId = state.pathParameters['bookId']!;
          return ReaderPage(bookId: bookId);
        },
      ),
      GoRoute(
        path: '/reader-settings',
        builder: (context, state) => const ReaderSettingsPage(),
      ),
      GoRoute(
        path: '/stats',
        builder: (context, state) => const StatsPage(),
      ),
      GoRoute(
        path: '/book/:bookId',
        builder: (context, state) {
          final bookId = state.pathParameters['bookId']!;
          return _BookDetailRouteWrapper(bookId: bookId);
        },
      ),
    ],
  );
}

class AppShell extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const AppShell({super.key, required this.navigationShell});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _BackPressHandler(navigationShell: navigationShell);
  }
}

class _BackPressHandler extends StatefulWidget {
  final StatefulNavigationShell navigationShell;

  const _BackPressHandler({required this.navigationShell});

  @override
  State<_BackPressHandler> createState() => _BackPressHandlerState();
}

class _BackPressHandlerState extends State<_BackPressHandler> {
  DateTime? _lastBackPress;

  // 左滑手势识别：左滑初速度阈值（像素/秒）与最小位移阈值（像素）
  // 同时满足「速度向左」或「位移向左且方向向左」任一条件即视为左滑
  static const double _leftSwipeVelocityThreshold = 350.0;
  static const double _leftSwipeDistanceThreshold = 120.0;

  // 横向拖拽追踪：起点 X 与最近一次更新 X
  double _dragStartX = 0;
  double _dragLastX = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // 判断宽屏：使用 shortestSide 避免高分辨率竖屏手机被误判。
    // 只有最短边 > 600 且 宽 > 高（横屏/桌面）才视为宽屏。
    final size = MediaQuery.of(context).size;
    final shortestSide = size.shortestSide;
    final isWideScreen = shortestSide > 600 && size.width > size.height;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;

        final currentIndex = widget.navigationShell.currentIndex;
        final router = GoRouter.of(context);

        // 1. 搜索/设置分支 → 直接回到书架，防止 router.canPop() 误判导致退出
        if (currentIndex != 0) {
          widget.navigationShell.goBranch(0);
          return;
        }

        // 2. 在书架首页，尝试 pop 当前顶层页面（reader、book detail 等）
        if (router.canPop()) {
          router.pop();
          return;
        }

        if (currentIndex == 0) {
          // 主页面（书架页）- 双击返回退出应用
          final now = DateTime.now();
          if (_lastBackPress != null &&
              now.difference(_lastBackPress!) < const Duration(seconds: 2)) {
            SystemNavigator.pop();
            return;
          }
          _lastBackPress = now;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text('再按一次返回键退出芸笈'),
                duration: Duration(seconds: 2),
              ),
            );
        } else {
          // 当前在搜索或设置分支 → 回到书架
          widget.navigationShell.goBranch(0);
        }
      },
      child: Scaffold(
        // 在 body 上叠加左滑手势识别，底部 NavigationBar 不参与，
        // 避免误触退出/回退。
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (details) {
            _dragStartX = details.localPosition.dx;
            _dragLastX = _dragStartX;
          },
          onHorizontalDragUpdate: (details) {
            _dragLastX = details.localPosition.dx;
          },
          onHorizontalDragEnd: (details) {
            final velocity = details.primaryVelocity ?? 0;
            // 横向位移：负值表示向左
            final distance = _dragLastX - _dragStartX;
            final isLeftward = distance < 0;
            // 判定为左滑：离手时向左初速度超过阈值，或位移足够大且方向向左
            if (velocity <= -_leftSwipeVelocityThreshold ||
                (isLeftward && distance <= -_leftSwipeDistanceThreshold)) {
              _handleLeftSwipe();
            }
          },
          child: widget.navigationShell,
        ),
        bottomNavigationBar: isWideScreen
            ? null
            : NavigationBar(
                selectedIndex: widget.navigationShell.currentIndex,
                onDestinationSelected: (index) {
                  widget.navigationShell.goBranch(
                    index,
                    initialLocation: index == widget.navigationShell.currentIndex,
                  );
                },
                destinations: [
                  NavigationDestination(
                    icon: const Icon(Icons.library_books_outlined),
                    selectedIcon: const Icon(Icons.library_books),
                    label: l10n.navBookshelf,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.search_outlined),
                    selectedIcon: const Icon(Icons.search),
                    label: l10n.navSearch,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.settings_outlined),
                    selectedIcon: const Icon(Icons.settings),
                    label: l10n.navSettings,
                  ),
                ],
              ),
      ),
    );
  }

  /// 处理左滑手势：
  /// 1. 若当前在搜索或设置分支 → 回到书架（不检查 canPop，避免误 pop 整个 Shell 退出程序）
  /// 2. 若当前有可弹出的页面（reader、book detail 等）→ 弹出返回上一级
  /// 3. 若当前已在书架首页 → 退出应用
  void _handleLeftSwipe() {
    final currentIndex = widget.navigationShell.currentIndex;
    final router = GoRouter.of(context);

    // 1. 搜索/设置分支 → 直接回到书架，防止 router.canPop() 误判导致退出
    if (currentIndex != 0) {
      widget.navigationShell.goBranch(0);
      return;
    }

    // 2. 在书架首页，尝试 pop 当前顶层页面（如 reader、book detail）
    if (router.canPop()) {
      router.pop();
      return;
    }

    // 3. 当前已在书架首页 → 双击返回退出应用
    final now = DateTime.now();
    if (_lastBackPress != null &&
        now.difference(_lastBackPress!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackPress = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('再按一次左滑退出芸笈'),
          duration: Duration(seconds: 2),
        ),
      );
  }
}

class App extends ConsumerStatefulWidget {
  final GoRouter router;

  const App({super.key, required this.router});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> {
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  DateTime? _lastGoalReminder;

  @override
  Widget build(BuildContext context) {
    ref.listen(dailyGoalProgressProvider, (previous, next) {
      if (previous?.valueOrNull?.isAchieved != false ||
          next.asData?.value.isAchieved != true ||
          !ref.read(dailyReadingGoalProvider).goalReminderEnabled) {
        return;
      }
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final messenger = _messengerKey.currentState;
      if (_lastGoalReminder == today || messenger == null) return;
      _lastGoalReminder = today;
      messenger.showSnackBar(const SnackBar(content: Text('已达成今日阅读目标')));
    });
    final appThemeMode = ref.watch(appThemeModeProvider);
    final accentColor = ref.watch(accentColorProvider);
    final brightness = ref.watch(
      readerSettingsProvider.select((s) => s.brightness),
    );
    final locale = ref.watch(localeProvider);
    final l10n = AppLocalizations.of(locale);

    final (theme, darkTheme, flutterThemeMode) = _resolveTheme(appThemeMode, accentColor);

    return MaterialApp.router(
      title: l10n.appName,
      debugShowCheckedModeBanner: false,
      theme: theme,
      darkTheme: darkTheme,
      themeMode: flutterThemeMode,
      locale: locale,
      supportedLocales: AppLocales.supported,
      // 使用 Global*Localizations.delegate（推荐做法）以保证所有 Material
      // 组件都能找到完整的本地化资源（日期格式、数字格式、文本方向等）。
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: widget.router,
      scaffoldMessengerKey: _messengerKey,
      builder: (context, child) {
        // 限制文本缩放因子，避免用户设置大字体导致UI溢出
        final mediaQuery = MediaQuery.of(context);
        final constrainedChild = MediaQuery(
          data: mediaQuery.copyWith(
            textScaler: mediaQuery.textScaler.clamp(maxScaleFactor: 1.3),
          ),
          child: child!,
        );
        return ResponsiveBreakpoints.builder(
          child: _BrightnessOverlay(brightness: brightness, child: constrainedChild),
          breakpoints: [
            // 使用 shortestSide 判断，避免高分辨率竖屏手机误判
            const Breakpoint(start: 0, end: 360, name: MOBILE),
            const Breakpoint(start: 361, end: 600, name: TABLET),
            const Breakpoint(start: 601, end: 900, name: DESKTOP),
            const Breakpoint(start: 901, end: double.infinity, name: '4K'),
          ],
        );
      },
    );
  }

  (ThemeData, ThemeData, ThemeMode) _resolveTheme(AppThemeMode mode, Color accent) {
    final isDark = AppTheme.isDark(mode);
    final themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    final baseTheme = AppTheme.getTheme(mode);
    final accentScheme = isDark
        ? AppTheme.darkColorScheme(accent)
        : AppTheme.lightColorScheme(accent);
    final selected = baseTheme.copyWith(
      colorScheme: baseTheme.colorScheme.copyWith(
        primary: accentScheme.primary,
        onPrimary: accentScheme.onPrimary,
        primaryContainer: accentScheme.primaryContainer,
        onPrimaryContainer: accentScheme.onPrimaryContainer,
      ),
    );
    return isDark
        ? (AppTheme.light, selected, themeMode)
        : (selected, AppTheme.dark, themeMode);
  }
}

class _BrightnessOverlay extends StatelessWidget {
  final double brightness;
  final Widget child;

  const _BrightnessOverlay({required this.brightness, required this.child});

  @override
  Widget build(BuildContext context) {
    if (brightness >= 1.0) return child;

    return ClipRect(
      child: ColorFiltered(
        colorFilter: ColorFilter.mode(
          Colors.black.withValues(alpha: 1.0 - brightness),
          BlendMode.srcOver,
        ),
        child: child,
      ),
    );
  }
}

/// 书籍详情页路由包装器：根据 bookId 从 Provider 获取书籍数据
class _BookDetailRouteWrapper extends ConsumerWidget {
  final String bookId;

  const _BookDetailRouteWrapper({required this.bookId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookAsync = ref.watch(bookByIdProvider(bookId));

    return bookAsync.when(
      data: (book) {
        if (book == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('书籍未找到')),
          );
        }
        return BookDetailPage(book: book);
      },
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        body: Center(child: Text('加载失败: $e')),
      ),
    );
  }
}