// 基础 widget 冒烟测试与统一返回导航测试。
import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yunji/app.dart';
import 'package:yunji/core/database/database.dart';
import 'package:yunji/state/library_state.dart';
import 'package:yunji/state/reading_stats_provider.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late GoRouter router;
  late List<MethodCall> platformCalls;
  var containerDisposed = false;

  setUp(() {
    containerDisposed = false;
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forExecutor(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        dbProvider.overrideWith((_) async => db),
        dailyGoalProgressProvider.overrideWith(
          (ref) async => const DailyGoalProgress(),
        ),
      ],
    );
    router = buildRouter();
    platformCalls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') platformCalls.add(call);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    router.dispose();
    if (!containerDisposed) container.dispose();
    unawaited(db.close());
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: App(router: router)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    container.dispose();
    containerDisposed = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
  }

  int currentNavIndex(WidgetTester tester) {
    return tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;
  }

  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  testWidgets('App boots without throwing', (WidgetTester tester) async {
    await pumpApp(tester);
    expect(find.byType(MaterialApp), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('root asks twice then confirms before exiting', (tester) async {
    await pumpApp(tester);

    await systemBack(tester);
    expect(find.text('再返回一次，确认退出芸笈'), findsOneWidget);
    expect(find.text('退出芸笈？'), findsNothing);
    expect(platformCalls, isEmpty);

    var backResult = tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('退出芸笈？'), findsOneWidget);
    expect(platformCalls, isEmpty);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(await backResult, isTrue);
    expect(find.text('退出芸笈？'), findsNothing);
    expect(platformCalls, isEmpty);

    await systemBack(tester);
    backResult = tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('退出'));
    await tester.pump();
    expect(await backResult, isTrue);
    expect(platformCalls.single.method, 'SystemNavigator.pop');
    await disposeApp(tester);
  });

  testWidgets('upper route and branch root go back without exit', (tester) async {
    await pumpApp(tester);

    router.push('/reader-settings');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('阅读设置'), findsOneWidget);
    expect(router.canPop(), isTrue);
    await systemBack(tester);
    expect(find.text('阅读设置'), findsNothing);
    expect(router.canPop(), isFalse);
    expect(platformCalls, isEmpty);

    router.go('/search');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(currentNavIndex(tester), 1);
    await systemBack(tester);
    expect(currentNavIndex(tester), 0);
    expect(platformCalls, isEmpty);
    expect(find.text('再返回一次，确认退出芸笈'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('child directory goes to its parent before exit prompt', (tester) async {
    final parent = await db.insertDirectory(
      DirectoriesCompanion.insert(name: '上级目录'),
    );
    final child = await db.insertDirectory(
      DirectoriesCompanion.insert(
        name: '子目录',
        parentId: Value(parent.id),
      ),
    );
    container.read(browsingDirectoryProvider.notifier).state = child.id;
    await pumpApp(tester);

    await systemBack(tester);
    expect(container.read(browsingDirectoryProvider), parent.id);
    expect(platformCalls, isEmpty);
    expect(find.text('再返回一次，确认退出芸笈'), findsNothing);

    await systemBack(tester);
    expect(container.read(browsingDirectoryProvider), isNull);
    expect(platformCalls, isEmpty);

    await systemBack(tester);
    expect(find.text('再返回一次，确认退出芸笈'), findsOneWidget);
    expect(platformCalls, isEmpty);
    await disposeApp(tester);
  });
}
