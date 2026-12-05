import 'dart:io' as io;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yunji/core/database/database.dart';
import 'package:yunji/core/database/tables.dart';
import 'package:yunji/state/library_state.dart';
import 'package:yunji/ui/pages/reader_page.dart';
import 'package:yunji/ui/widgets/reader_controls.dart';

void main() {
  late AppDatabase db;
  late io.Directory temp;
  late String bookId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forExecutor(NativeDatabase.memory());
    temp = await io.Directory.systemTemp.createTemp('yunji-reader-ui-');
    bookId = '11111111-1111-1111-1111-111111111111';
    final file = io.File('${temp.path}/test.txt');
    await file.writeAsString(List.generate(60, (i) => '这是第 $i 段，用于验证阅读器手势和分页。').join('\n\n'));
    await db.insertBook(BooksCompanion.insert(
      id: Value(bookId),
      title: '手势测试书',
      format: BookFormat.txt,
      filePath: file.path,
      fileSize: await file.length(),
      fileHash: 'a'.padRight(64, 'a'),
    ));

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (call) async {
      if (call.method == 'speak') return 1;
      return 1;
    });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
    await db.close();
    await temp.delete(recursive: true);
  });

  Future<void> pumpReader(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWith((_) async => db),
        proUnlockedProvider.overrideWith((ref) => true),
      ],
      child: MaterialApp.router(
        locale: const Locale('zh'),
        supportedLocales: const [Locale('zh'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        routerConfig: GoRouter(
          initialLocation: '/reader/$bookId',
          routes: [
            GoRoute(
              path: '/reader/:bookId',
              builder: (context, state) => ReaderPage(bookId: bookId),
            ),
          ],
        ),
      ),
    ));
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
      if (find.byType(PageView).evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(find.byType(PageView), findsOneWidget);
  }

  testWidgets('first page tap opens reader controls', (tester) async {
    await pumpReader(tester);
    expect(find.byTooltip('语音朗读'), findsNothing);

    await tester.tapAt(tester.getCenter(find.byType(PageView)));
    await tester.pump();

    expect(find.byTooltip('语音朗读'), findsOneWidget);
  });

  testWidgets('reader controls adjust TTS speed quickly', (tester) async {
    await pumpReader(tester);
    await tester.tapAt(tester.getCenter(find.byType(PageView)));
    await tester.pump();

    // 默认语速 0.5 显示为 1.0×，可在此直接切换。
    expect(find.text('1.0×'), findsOneWidget);
    await tester.tap(find.text('1.0×'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.6×'));
    await tester.pumpAndSettle();

    expect(find.text('1.6×'), findsWidgets);
  });

  testWidgets('top toolbar fits a narrow width', (tester) async {
    // 360 逻辑宽度下，顶部工具栏（含朗读/编码按钮）不得溢出。
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: ReaderControls(
              position: ReaderControlsPosition.top,
              progress: 0,
              onBack: () {},
              onToc: () {},
              onSearch: () {},
              onBookmark: () {},
              onTtsToggle: () {},
              onEncoding: () {},
              onMenuSelected: (_) {},
            ),
          ),
        ),
      ),
    ));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('two finger pinch increases text zoom level', (tester) async {
    await pumpReader(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReaderPage)),
      listen: false,
    );
    expect(container.read(readerSettingsProvider).zoomLevel, 1.0);

    // 双指从中心向两侧张开，应放大字号（zoomLevel 增大）。
    final center = tester.getCenter(find.byType(PageView));
    final first = await tester.startGesture(center - const Offset(40, 0));
    final second = await tester.startGesture(center + const Offset(40, 0));
    await tester.pump();

    for (var i = 0; i < 6; i++) {
      await first.moveBy(const Offset(-8, 0));
      await second.moveBy(const Offset(8, 0));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await first.up();
    await second.up();
    await tester.pumpAndSettle();

    expect(container.read(readerSettingsProvider).zoomLevel, greaterThan(1.0));
  });

  testWidgets('bottom toolbar fits a narrow width', (tester) async {
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 360,
              child: ReaderControls(
                position: ReaderControlsPosition.bottom,
                progress: 0.4,
                currentPage: 2,
                totalPages: 101,
                chapterTitle: '五行大义',
                showTextControls: true,
                onSmartCenter: () {},
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}
