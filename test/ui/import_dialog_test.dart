import 'dart:async';
import 'dart:io' as io;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yunji/core/database/database.dart';
import 'package:yunji/core/library_service.dart';
import 'package:yunji/state/library_state.dart';
import 'package:yunji/ui/widgets/import_dialog.dart';

const _saf = MethodChannel('com.example.yunji/saf');
const _tree = 'content://test/tree';
const _first = 'content://test/first';
const _second = 'content://test/second';

class _TestService extends LibraryServiceNotifier {
  _TestService(this.service);
  final LibraryService service;

  @override
  Future<LibraryService?> build() async => service;
}

void main() {
  late AppDatabase db;
  late LibraryService service;
  late io.Directory temp;
  late Directory folder;
  late GlobalKey<NavigatorState> navigator;
  late String firstPath;
  late String secondPath;
  late TestDefaultBinaryMessenger messenger;

  setUp(() async {
    temp = await io.Directory.systemTemp.createTemp('yunji-import-ui-');
    db = AppDatabase.forExecutor(NativeDatabase.memory());
    folder = await db.insertDirectory(DirectoriesCompanion.insert(name: '当前书架'));
    service = await LibraryService.open(db: db, coverDir: temp.path, cacheDir: temp.path);
    firstPath = (await io.File(p.join(temp.path, 'first.txt')).writeAsString('first book content')).path;
    secondPath = (await io.File(p.join(temp.path, 'second.txt')).writeAsString('different second book content')).path;
    navigator = GlobalKey<NavigatorState>();
    messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(_saf, null);
    await service.dispose();
    // 未取消的 Drift 查询流会让 close() 无限等待；测试隔离已由独立内存库保证。
    unawaited(db.close());
    await temp.delete(recursive: true);
  });

  Future<void> openImport(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWith((_) async => db),
        libraryServiceProvider.overrideWith(() => _TestService(service)),
      ],
      child: MaterialApp(
        navigatorKey: navigator,
        locale: const Locale('zh'),
        supportedLocales: const [Locale('zh'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: ThemeData(platform: TargetPlatform.android),
        home: Scaffold(body: Builder(builder: (context) {
          return TextButton(
            onPressed: () => showDialog<void>(context: context,
              builder: (_) => ImportDialog(targetDirectoryId: folder.id)),
            child: const Text('书架底页'),
          );
        })),
      ),
    ));
    await tester.tap(find.text('书架底页'));
    await tester.pumpAndSettle();
    // ignore: avoid_print
    print('IMPORTDIALOG=${find.byType(ImportDialog).evaluate().length} ALERT=${find.byType(AlertDialog).evaluate().length}');
    print('DIALOG TEXTS: ${find.byType(Text).evaluate().map((e) => (e.widget as Text).data).toList()}');
  }

  Future<void> startDirectory(WidgetTester tester) async {
    await tester.tap(find.text('导入整个目录'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '导入批次');
    await tester.tap(find.text('确认导入'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> waitFor(WidgetTester tester, bool Function() predicate) async {
    for (var i = 0; i < 100 && !predicate(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(predicate(), isTrue);
  }

  /// 卸载组件并清空 Drift 在 provider 销毁时注册的零延迟定时器。
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    // Drift 在流取消后异步注册零延迟定时器，多泵几帧确保其被处理。
    for (var i = 0; i < 4; i++) {
      await tester.pump(Duration.zero);
    }
  }

  testWidgets('SAF picker cancellation keeps the only import dialog open', (tester) async {
    messenger.setMockMethodCallHandler(_saf, (call) async {
      expect(call.method, 'pickDirectory');
      return null;
    });
    await openImport(tester);
    await tester.tap(find.text('导入整个目录'));
    await tester.pumpAndSettle();
    expect(find.text('导入电子书'), findsOneWidget);
    expect(find.text('确认导入'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    await finish(tester);
  });

  testWidgets('nested SAF directory imports under the browsed directory with a single batch ID', (tester) async {
    messenger.setMockMethodCallHandler(_saf, (call) async {
      switch (call.method) {
        case 'pickDirectory': return _tree;
        case 'listFiles': return [
          {'uri': _first, 'name': 'first.txt', 'path': ''},
          {'uri': _second, 'name': 'second.txt', 'path': '内层'},
        ];
        case 'readFile': return call.arguments == _first ? firstPath : secondPath;
      }
      throw StateError('Unexpected ${call.method}');
    });
    await openImport(tester);
    await startDirectory(tester);
    await waitFor(tester, () => find.textContaining('导入完成：2 成功').evaluate().isNotEmpty);
    final imported = (await db.getChildDirectories(folder.id)).single;
    final child = (await db.getChildDirectories(imported.id)).single;
    expect(imported.name, '导入批次');
    expect(child.name, '内层');
    expect((await db.getBooksInDirectory(imported.id)).single.fileUri, _first);
    expect((await db.getBooksInDirectory(child.id)).single.fileUri, _second);
    final batch = (await db.getImportBatches()).single;
    expect(batch.bookCount, 2);
    expect(batch.sessionId, isNotNull);
    await finish(tester);
  });

  testWidgets('scan asks to set a directory when no watched directory exists', (tester) async {
    await openImport(tester);
    await tester.tap(find.text('开始扫描'));
    await tester.pumpAndSettle();
    expect(find.text('设置扫描目录'), findsOneWidget);
    expect(find.text('扫描常见目录'), findsOneWidget);
    expect(find.text('选择目录'), findsOneWidget);
    await tester.tap(find.text('取消').last);
    await tester.pumpAndSettle();
    expect(find.text('设置扫描目录'), findsNothing);
    expect(find.text('导入电子书'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('scan can pick and persist a SAF folder when none is configured', (tester) async {
    messenger.setMockMethodCallHandler(_saf, (call) async {
      switch (call.method) {
        case 'pickDirectory': return _tree;
        case 'listFiles': return [
          {'uri': _first, 'name': 'first.txt', 'path': ''},
        ];
        case 'readFile': return firstPath;
      }
      throw StateError('Unexpected ${call.method}');
    });
    await openImport(tester);
    await tester.tap(find.text('开始扫描'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择目录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await waitFor(tester, () => find.textContaining('导入完成：1 成功').evaluate().isNotEmpty);

    final watched = await db.getActiveWatchedDirectories();
    expect(watched.single.path, _tree);
    final root = (await db.getChildDirectories(folder.id)).single;
    expect(root.name, 'tree');
    expect((await db.getBooksInDirectory(root.id)).single.fileUri, _first);
    await finish(tester);
  });

  testWidgets('scan imports watched folder under its own name and subfolders', (tester) async {
    late io.Directory watched;
    await tester.runAsync(() async {
      watched = await io.Directory(p.join(temp.path, '我的书库')).create();
      await io.File(p.join(watched.path, 'root.txt')).writeAsString('watched root book');
      await io.Directory(p.join(watched.path, '内层')).create();
      await io.File(p.join(watched.path, '内层', 'nested.txt'))
          .writeAsString('watched nested book');
      await db.addWatchedDirectory(watched.path);
    });

    await openImport(tester);
    await tester.tap(find.text('开始扫描'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await waitFor(tester, () => find.textContaining('导入完成：2 成功').evaluate().isNotEmpty);

    final root = (await db.getChildDirectories(folder.id)).single;
    expect(root.name, '我的书库');
    expect((await db.getBooksInDirectory(root.id)).map((b) => b.title), contains('root'));
    final child = (await db.getChildDirectories(root.id)).single;
    expect(child.name, '内层');
    expect((await db.getBooksInDirectory(child.id)).single.title, 'nested');
    await finish(tester);
  });

  testWidgets('cancelling a slow task preserves completed writes and cannot pop a later route', (tester) async {
    final slowRead = Completer<String>();
    var readingSecond = false;
    messenger.setMockMethodCallHandler(_saf, (call) async {
      switch (call.method) {
        case 'pickDirectory': return _tree;
        case 'listFiles': return [
          {'uri': _first, 'name': 'first.txt', 'path': ''},
          {'uri': _second, 'name': 'second.txt', 'path': '取消后不建'},
        ];
        case 'readFile':
          if (call.arguments == _first) return firstPath;
          readingSecond = true;
          return slowRead.future;
      }
      throw StateError('Unexpected ${call.method}');
    });
    await openImport(tester);
    await startDirectory(tester);
    await waitFor(tester, () => readingSecond);
    await tester.tap(find.text('取消导入'));
    await tester.pump();
    unawaited(navigator.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('后来打开的页面')),
    )));
    await tester.pump(const Duration(milliseconds: 350));
    slowRead.complete(secondPath);
    await waitFor(tester, () => find.textContaining('已取消导入，已写入的结果保留：1 成功').evaluate().isNotEmpty);
    expect(find.text('后来打开的页面'), findsOneWidget);
    expect(find.textContaining('导入完成'), findsNothing);
    final imported = (await db.getChildDirectories(folder.id)).single;
    expect(await db.getChildDirectories(imported.id), isEmpty);
    expect((await db.getBooksInDirectory(imported.id)).single.fileUri, _first);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('导入电子书'), findsOneWidget);
    await finish(tester);
  });
}
