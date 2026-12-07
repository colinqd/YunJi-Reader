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
import 'ui/pages/playlist_detail_page.dart';
import 'ui/pages/playlists_page.dart';
import 'ui/pages/reader_page.dart';
import 'ui/pages/reader_settings_page.dart';
import 'ui/pages/search_page.dart';
import 'ui/pages/settings_page.dart';
import 'ui/pages/stats_page.dart';
import 'ui/pages/tts_voice_page.dart';
import 'ui/theme/app_theme.dart';
import 'state/providers.dart';

final _backHandlerKey = GlobalKey<_BackPressHandlerState>();

GoRouter buildRouter() {
  final rootNavigatorKey = GlobalKey<NavigatorState>();
  return GoRouter(
    navigatorKey: rootNavigatorKey,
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
          return ReaderPage(
            bookId: bookId,
            playlistId: state.uri.queryParameters['playlistId'],
            autoplay: state.uri.queryParameters['autoplay'] == '1',
          );
        },
      ),
      GoRoute(
        path: '/playlists',
        builder: (context, state) => const PlaylistsPage(),
      ),
      GoRoute(
        path: '/playlists/:playlistId',
        builder: (context, state) {
          final playlistId = state.pathParameters['playlistId']!;
          return PlaylistDetailPage(playlistId: playlistId);
        },
      ),
      GoRoute(
        path: '/reader-settings',
        builder: (context, state) => const ReaderSettingsPage(),
      ),
      GoRoute(
        path: '/reader-tts-voice',
        builder: (context, state) => const TtsVoicePage(),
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
    return _BackPressHandler(
      key: _backHandlerKey,
      navigationShell: navigationShell,
    );
  }
}

class _BackPressHandler extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;

  const _BackPressHandler({
    super.key,
    required this.navigationShell,
  });

  @override
  ConsumerState<_BackPressHandler> createState() => _BackPressHandlerState();
}

class _BackPressHandlerState extends ConsumerState<_BackPressHandler> {
  DateTime? _lastBackPress;
  bool _exitDialogOpen = false;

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
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) handleBack();
      },
      child: Scaffold(
        // 不再叠加全局横向拖动：系统返回手势已经会触发 PopScope，
        // 两套识别同时执行会把一次边缘滑动计成两次返回。
        body: widget.navigationShell,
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

  /// 统一处理系统返回键和屏幕边缘返回手势。
  Future<void> handleBack() async {
    if (_exitDialogOpen) return;

    final router = GoRouter.of(context);

    // 阅读器、书籍详情、阅读设置、统计以及对话框优先返回上一层。
    // 不能根据 URI 判断：命令式 push 产生的 ImperativeRouteMatch 仍可能显示根 URI。
    if (router.canPop()) {
      _lastBackPress = null;
      // maybePop 会尊重导入等忙碌状态下的 PopScope(canPop: false)。
      await router.routerDelegate.popRoute();
      return;
    }

    // 搜索/设置是独立的导航分支，根页面返回书架而不是退出应用。
    if (widget.navigationShell.currentIndex != 0) {
      _lastBackPress = null;
      widget.navigationShell.goBranch(0);
      return;
    }

    // 书籍/目录多选状态下，返回键先退出选择模式。
    if (ref.read(selectedBooksProvider).isNotEmpty) {
      _lastBackPress = null;
      ref.read(selectedBooksProvider.notifier).clearSelection();
      return;
    }
    if (ref.read(selectedDirectoriesProvider).isNotEmpty) {
      _lastBackPress = null;
      ref.read(selectedDirectoriesProvider.notifier).state = {};
      return;
    }

    // 书架内的目录只是 Provider 状态，不会新增路由；返回时先回上级目录。
    final directoryId = ref.read(browsingDirectoryProvider);
    if (directoryId != null) {
      String? parentId;
      final directory = ref.read(directoryByIdProvider(directoryId)).valueOrNull;
      if (directory != null) {
        parentId = directory.parentId;
      } else {
        try {
          final db = await ref.read(dbProvider.future);
          parentId = (await db.getDirectoryById(directoryId)).parentId;
        } catch (_) {
          // 目录可能已被删除；无法取得父目录时回到书架根级。
          parentId = null;
        }
      }
      if (!mounted) return;
      _lastBackPress = null;
      ref.read(selectedBooksProvider.notifier).clearSelection();
      ref.read(browsingDirectoryProvider.notifier).state = parentId;
      return;
    }

    final now = DateTime.now();
    if (_lastBackPress == null ||
        now.difference(_lastBackPress!) >= const Duration(seconds: 2)) {
      _lastBackPress = now;
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('再返回一次，确认退出芸笈'),
            duration: Duration(seconds: 2),
          ),
        );
      return;
    }

    _lastBackPress = null;
    await _confirmExit();
  }

  Future<void> _confirmExit() async {
    if (_exitDialogOpen || !mounted) return;
    _exitDialogOpen = true;
    final shouldExit = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        title: const Text('退出芸笈？'),
        content: const Text('确定要退出应用吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    _exitDialogOpen = false;
    if (shouldExit == true) {
      await SystemNavigator.pop();
    }
  }
}

class App extends ConsumerStatefulWidget {
  final GoRouter router;

  const App({super.key, required this.router});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with WidgetsBindingObserver {
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  DateTime? _lastGoalReminder;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    final router = widget.router;
    if (router.canPop()) {
      // 交给 Navigator 处理普通页面和对话框；即使 PopScope 阻止关闭，
      // 也必须返回 true，不能让事件继续传到系统并退出 Activity。
      await router.routerDelegate.popRoute();
      return true;
    }

    final handler = _backHandlerKey.currentState;
    if (handler == null) return false;
    await handler.handleBack();
    return true;
  }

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