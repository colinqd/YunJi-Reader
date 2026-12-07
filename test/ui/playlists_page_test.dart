import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yunji/core/database/database.dart';
import 'package:yunji/state/library_state.dart';
import 'package:yunji/ui/pages/playlists_page.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer providers;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forExecutor(NativeDatabase.memory());
    providers = ProviderContainer(
      overrides: [dbProvider.overrideWith((_) async => db)],
    );
  });

  tearDown(() async {
    providers.dispose();
    // 未取消的 Drift 查询流会让 close() 无限等待；测试隔离由独立内存库保证。
    unawaited(db.close());
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: providers,
        child: const MaterialApp(
          locale: Locale('zh'),
          supportedLocales: [Locale('zh'), Locale('en')],
          localizationsDelegates: [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: PlaylistsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('新建播放列表后展示，删除后回到空状态', (tester) async {
    await pumpPage(tester);
    expect(find.text('还没有播放列表'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '我的歌单');
    await tester.tap(find.widgetWithText(FilledButton, '创建'));
    await tester.pumpAndSettle();

    expect(find.text('我的歌单'), findsOneWidget);
    expect(find.text('0 项'), findsOneWidget);

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();

    expect(find.text('我的歌单'), findsNothing);
    expect(find.text('还没有播放列表'), findsOneWidget);
  });

  testWidgets('长按多选、全选并批量删除播放列表', (tester) async {
    await db.insertPlaylist(PlaylistsCompanion.insert(name: '列表A'));
    await db.insertPlaylist(PlaylistsCompanion.insert(name: '列表B'));
    await pumpPage(tester);

    await tester.longPress(find.text('列表A'));
    await tester.pumpAndSettle();
    expect(find.text('已选择 1 项'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.select_all));
    await tester.pumpAndSettle();
    expect(find.text('已选择 2 项'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();

    expect(find.text('还没有播放列表'), findsOneWidget);
  });

  testWidgets('左滑显示删除按钮并可删除播放列表', (tester) async {
    await db.insertPlaylist(PlaylistsCompanion.insert(name: '侧滑列表'));
    await pumpPage(tester);

    await tester.drag(find.text('侧滑列表'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('删除'), findsOneWidget);

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();

    expect(find.text('还没有播放列表'), findsOneWidget);
  });
}
