import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:yunji/core/database/database.dart';
import 'package:yunji/core/database/tables.dart' as tables;
import 'package:yunji/state/library_state.dart';
import 'package:yunji/ui/pages/playlist_detail_page.dart';

BooksCompanion _book(String id, String title, tables.BookFormat format) =>
    BooksCompanion.insert(
      id: Value(id),
      title: title,
      format: format,
      filePath: '$id.mp3',
      fileSize: 1,
      fileHash: id.replaceAll('-', '').padRight(64, '0'),
    );

void main() {
  late AppDatabase db;
  late ProviderContainer providers;
  late String playlistId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forExecutor(NativeDatabase.memory());
    providers = ProviderContainer(
      overrides: [dbProvider.overrideWith((_) async => db)],
    );
    final playlist = await db.insertPlaylist(
      PlaylistsCompanion.insert(name: '测试列表'),
    );
    playlistId = playlist.id;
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
        child: MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: const [Locale('zh'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: PlaylistDetailPage(playlistId: playlistId),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('展示条目并移除', (tester) async {
    final alpha = const Uuid().v4();
    final beta = const Uuid().v4();
    await db.insertBook(_book(alpha, 'Alpha', tables.BookFormat.audio));
    await db.insertBook(_book(beta, 'Beta', tables.BookFormat.txt));
    await db.addBookToPlaylist(playlistId, alpha);
    await db.addBookToPlaylist(playlistId, beta);

    await pumpPage(tester);
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsOneWidget);

    // 定位 Alpha 所在条目的溢出菜单（避免依赖 AppBar 菜单的下标顺序）
    final alphaTile = find.ancestor(
      of: find.text('Alpha'),
      matching: find.byType(ListTile),
    );
    await tester.tap(
      find.descendant(
        of: alphaTile,
        matching: find.byType(PopupMenuButton<String>),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('从列表移除'));
    await tester.pump();

    // 数据库写入与流刷新都是异步的，等待条目从界面消失后再断言
    for (var i = 0; i < 50; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
      if (find.text('Alpha').evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();

    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Beta'), findsOneWidget);
    expect(await db.getPlaylistBooks(playlistId), hasLength(1));
  });

  testWidgets('通过添加弹窗加入书籍', (tester) async {
    final alpha = const Uuid().v4();
    final gamma = const Uuid().v4();
    await db.insertBook(_book(alpha, 'Alpha', tables.BookFormat.audio));
    await db.insertBook(_book(gamma, 'Gamma', tables.BookFormat.txt));
    await db.addBookToPlaylist(playlistId, alpha);

    await pumpPage(tester);
    await tester.tap(find.byIcon(Icons.playlist_add));
    await tester.pumpAndSettle();

    // Alpha 已在列表中，只应看到 Gamma
    expect(find.text('Gamma'), findsOneWidget);
    await tester.tap(find.text('Gamma'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '添加 (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Gamma'), findsOneWidget);
    expect(await db.getPlaylistBooks(playlistId), hasLength(2));
  });

  testWidgets('长按多选、全选并批量从列表移除', (tester) async {
    final alpha = const Uuid().v4();
    final beta = const Uuid().v4();
    await db.insertBook(_book(alpha, 'Alpha', tables.BookFormat.audio));
    await db.insertBook(_book(beta, 'Beta', tables.BookFormat.txt));
    await db.addBookToPlaylist(playlistId, alpha);
    await db.addBookToPlaylist(playlistId, beta);

    await pumpPage(tester);
    await tester.longPress(find.text('Alpha'));
    await tester.pumpAndSettle();
    expect(find.text('已选择 1 项'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.select_all));
    await tester.pumpAndSettle();
    expect(find.text('已选择 2 项'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.playlist_remove));
    await tester.pump();

    for (var i = 0; i < 50; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();

    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Beta'), findsNothing);
    expect(await db.getPlaylistBooks(playlistId), isEmpty);
  });
}
