import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:responsive_framework/responsive_framework.dart';

import 'l10n/app_localizations.dart';
import 'l10n/app_locales.dart';
import 'models/book.dart';
import 'state/library_state.dart';
import 'ui/pages/book_detail_page.dart';
import 'ui/pages/bookshelf_page.dart';
import 'ui/pages/reader_page.dart';
import 'ui/pages/search_page.dart';
import 'ui/pages/settings_page.dart';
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
        if (didPop) return;

        final currentIndex = widget.navigationShell.currentIndex;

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
          // 非主页面（搜索、设置）- 回退到主页面
          widget.navigationShell.goBranch(0);
        }
      },
      child: Scaffold(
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
}

class App extends ConsumerWidget {
  final GoRouter router;

  const App({super.key, required this.router});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appThemeMode = ref.watch(appThemeModeProvider);
    final accentColor = ref.watch(accentColorProvider);
    final brightness = ref.watch(
      settingsNotifierProvider.select((s) => s.brightness),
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
      routerConfig: router,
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
    switch (mode) {
      case AppThemeMode.light:
        return (
          AppTheme.light.copyWith(colorScheme: AppTheme.lightColorScheme(accent)),
          AppTheme.dark.copyWith(colorScheme: AppTheme.darkColorScheme(accent)),
          ThemeMode.light,
        );
      case AppThemeMode.dark:
        return (
          AppTheme.dark.copyWith(colorScheme: AppTheme.darkColorScheme(accent)),
          AppTheme.dark.copyWith(colorScheme: AppTheme.darkColorScheme(accent)),
          ThemeMode.dark,
        );
      case AppThemeMode.sepia:
        return (
          AppTheme.sepia.copyWith(colorScheme: AppTheme.lightColorScheme(accent)),
          AppTheme.dark.copyWith(colorScheme: AppTheme.darkColorScheme(accent)),
          ThemeMode.light,
        );
    }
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
          Colors.black.withOpacity(1.0 - brightness),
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