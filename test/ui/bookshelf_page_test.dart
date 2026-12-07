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
import 'package:yunji/models/book.dart';
import 'package:yunji/state/library_state.dart';
import 'package:yunji/state/settings_state.dart';
import 'package:yunji/ui/pages/book_detail_page.dart';
import 'package:yunji/ui/pages/bookshelf_page.dart';
import 'package:yunji/ui/widgets/book_card.dart';

final _bookIds = <String, String>{};

String _idFor(String title) => _bookIds.putIfAbsent(
      title,
      () => const Uuid().v4(),
    );

BooksCompanion _book(String title, tables.BookFormat format, {double progress = 0, String? batchId}) =>
    BooksCompanion.insert(
      id: Value(_idFor(title)), title: title, format: format, filePath: '$title.txt',
      fileSize: 100, fileHash: title.padRight(64, '0'), readingProgress: Value(progress),
      importSessionId: Value(batchId),
    );

void main() {
  late AppDatabase db;
  late ProviderContainer providers;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forExecutor(NativeDatabase.memory());
    providers = ProviderContainer(overrides: [
      dbProvider.overrideWith((_) async => db),
      libraryServiceProvider.overrideWith(_NoLibraryService.new),
    ]);
  });
  tearDown(() async {
    providers.dispose();
    // 未取消的 Drift 查询流会让 close() 无限等待；测试隔离已由独立内存库保证，
    // 这里不让收尾阻塞整个测试套件。
    unawaited(db.close());
  });

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(UncontrolledProviderScope(
      container: providers,
      child: MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: const [Locale('zh'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: page,
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('format and progress changes independently repaint the bookshelf', (tester) async {
    await db.insertBook(_book('Alpha', tables.BookFormat.txt));
    await db.insertBook(_book('Beta', tables.BookFormat.pdf, progress: 0.5));
    await pumpPage(tester, const BookshelfPage());
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsOneWidget);

    await providers.read(bookshelfFilterFormatProvider.notifier).set(BookFormat.txt);
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsNothing);

    await providers.read(bookshelfFilterReadingStatusProvider.notifier).set(ReadingStatusFilter.reading);
    await tester.pumpAndSettle();
    expect(find.text('没有符合筛选条件的书籍'), findsOneWidget);

    await providers.read(bookshelfFilterFormatProvider.notifier).set(null);
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Beta'), findsOneWidget);
  });

  testWidgets('sections and sort apply in list and grid and survive recreation', (tester) async {
    await db.insertBook(_book('Alpha', tables.BookFormat.txt));
    await db.insertBook(_book('Beta', tables.BookFormat.txt));
    await db.insertBook(_book('Gamma', tables.BookFormat.pdf));
    await pumpPage(tester, const BookshelfPage());
    await providers.read(bookshelfGroupProvider.notifier).set(BookshelfGroupMode.byFormat);
    await providers.read(bookshelfSortOrderProvider.notifier).set(true);
    await tester.pumpAndSettle();
    expect(find.text('TXT · 2'), findsOneWidget);
    expect(find.text('PDF · 1'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Beta')).dy, lessThan(tester.getTopLeft(find.text('Alpha')).dy));

    await providers.read(pageLayoutModeProvider.notifier).set(true);
    await tester.pumpAndSettle();
    expect(find.byType(BookCard), findsNWidgets(3));
    expect(find.text('TXT · 2'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Beta')).dx, lessThan(tester.getTopLeft(find.text('Alpha')).dx));

    final restarted = ProviderContainer();
    addTearDown(restarted.dispose);
    restarted.read(bookshelfGroupProvider);
    restarted.read(bookshelfSortOrderProvider);
    restarted.read(pageLayoutModeProvider);
    await tester.pumpAndSettle();
    expect(restarted.read(bookshelfGroupProvider), BookshelfGroupMode.byFormat);
    expect(restarted.read(bookshelfSortOrderProvider), isTrue);
    expect(restarted.read(pageLayoutModeProvider), isTrue);
  });

  testWidgets('single move removes only the current relationship and can target a subfolder', (tester) async {
    final source = await db.insertDirectory(DirectoriesCompanion.insert(name: '来源'));
    final other = await db.insertDirectory(DirectoriesCompanion.insert(name: '其他'));
    final parent = await db.insertDirectory(DirectoriesCompanion.insert(name: '目标上级'));
    final target = await db.insertDirectory(DirectoriesCompanion.insert(name: '子目标', parentId: Value(parent.id)));
    await db.insertBook(_book('Alpha', tables.BookFormat.txt));
    await db.addBookToDirectory(source.id, _idFor('Alpha'));
    await db.addBookToDirectory(other.id, _idFor('Alpha'));
    providers.read(browsingDirectoryProvider.notifier).state = source.id;
    await pumpPage(tester, const BookshelfPage());

    await tester.longPress(find.text('Alpha'));
    await tester.pumpAndSettle();
    // 长按进入多选，通过选择顶栏菜单执行移动。
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('移动到目录'));
    await tester.tap(find.text('移动到目录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('目标上级'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('子目标'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移到此目录'));
    await tester.pumpAndSettle();

    expect(await db.getDirectoriesForBook(_idFor('Alpha')), unorderedEquals([other.id, target.id]));
    expect(find.text('此目录暂无书籍'), findsOneWidget);
  });

  testWidgets('长按进入多选、全选并批量删除书籍', (tester) async {
    await db.insertBook(_book('Alpha', tables.BookFormat.txt));
    await db.insertBook(_book('Beta', tables.BookFormat.txt));
    await pumpPage(tester, const BookshelfPage());

    await tester.longPress(find.text('Alpha'));
    await tester.pumpAndSettle();
    expect(find.text('已选择 1 本'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.select_all));
    await tester.pumpAndSettle();
    expect(find.text('已选择 2 本'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(find.text('同时删除本地文件'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    for (var i = 0; i < 50; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();

    expect(await db.getBookById(_idFor('Alpha')), isNull);
    expect(await db.getBookById(_idFor('Beta')), isNull);
  });

  testWidgets('detail creates and links a tag using its UUID', (tester) async {    await db.insertBook(_book('Alpha', tables.BookFormat.txt));
    final book = (await db.getBookById(_idFor('Alpha')))!;
    await pumpPage(tester, BookDetailPage(book: BookUiModel.fromTable(book)));
    await tester.ensureVisible(find.text('添加标签'));
    await tester.tap(find.text('添加标签'));
    await tester.pumpAndSettle();
    final input = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
    await tester.enterText(input, '回归标签');
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();
    final tag = (await db.getTagsForBook(_idFor('Alpha'))).single;
    expect(tag.name, '回归标签');
    expect(tag.id, matches(RegExp(r'^[0-9a-f-]{36}$')));
    expect(find.text('标签"回归标签"已添加'), findsOneWidget);
  });
}

class _NoLibraryService extends LibraryServiceNotifier {
  @override
  build() async => null;
}
