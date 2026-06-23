// BaseFileScanner 目录扫描单元测试：
// 覆盖多层级递归遍历、maxDepth 截断、扩展名过滤、系统目录跳过、边界情况。
import 'dart:io' as io;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:yunji/core/database/database.dart';
import 'package:yunji/core/scanner/file_scanner.dart';
import 'package:drift/native.dart';

void main() {
  late io.Directory tempRoot;
  late AppDatabase db;
  late BaseFileScanner scanner;

  setUp(() async {
    tempRoot = await io.Directory.systemTemp.createTemp('scanner_test_');
    // 内存数据库：无需 path_provider，纯内存生命周期与测试一致。
    db = AppDatabase.forExecutor(NativeDatabase.memory());
    scanner = BaseFileScanner(db);
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
    await db.close();
  });

  /// 创建一个含指定扩展名的文件并返回绝对路径。
  Future<String> makeFile(String relPath, {String content = ''}) async {
    final fullPath = p.join(tempRoot.path, relPath);
    final file = io.File(fullPath);
    await file.parent.create(recursive: true);
    await file.writeAsString(content);
    return fullPath;
  }

  group('scanDirectory — 多层级递归遍历', () {
    test('递归命中所有层级的受支持文件', () async {
      // 构造目录树：
      //   root/a.epub
      //   root/sub1/b.pdf
      //   root/sub1/deep/c.txt
      //   root/sub2/d.epub
      final f1 = await makeFile('a.epub');
      final f2 = await makeFile(p.join('sub1', 'b.pdf'));
      final f3 = await makeFile(p.join('sub1', 'deep', 'c.txt'));
      final f4 = await makeFile(p.join('sub2', 'd.epub'));

      final results = await scanner.scanDirectory(tempRoot.path);

      final paths = results.map((r) => r.filePath).toSet();
      expect(paths, containsAll([f1, f2, f3, f4]));
      expect(results.length, 4);
    });

    test('结果包含正确的大小与扩展名信息', () async {
      await makeFile('book.epub', content: 'hello world');

      final results = await scanner.scanDirectory(tempRoot.path);
      expect(results.length, 1);
      expect(results.first.extension, 'epub');
      expect(results.first.fileSize, 'hello world'.length);
      expect(results.first.modifiedAt, isNotNull);
    });
  });

  group('scanDirectory — maxDepth 截断', () {
    test('maxDepth=0 仅扫描顶层目录', () async {
      await makeFile('top.epub');
      await makeFile(p.join('sub', 'deep.epub'));

      final results = await scanner.scanDirectory(tempRoot.path, maxDepth: 0);

      expect(results.length, 1);
      expect(p.basename(results.first.filePath), 'top.epub');
    });

    test('maxDepth=1 命中顶层 + 一级子目录', () async {
      await makeFile('top.epub');
      await makeFile(p.join('sub', 'level1.epub'));
      await makeFile(p.join('sub', 'nested', 'level2.epub'));

      final results = await scanner.scanDirectory(tempRoot.path, maxDepth: 1);

      expect(results.length, 2);
      final names = results.map((r) => p.basename(r.filePath)).toSet();
      expect(names, containsAll(['top.epub', 'level1.epub']));
      expect(names, isNot(contains('level2.epub')));
    });
  });

  group('scanDirectory — 扩展名过滤', () {
    test('allowedExtensions 仅返回指定扩展名', () async {
      await makeFile('a.epub');
      await makeFile('b.pdf');
      await makeFile('c.txt');

      final results = await scanner.scanDirectory(
        tempRoot.path,
        allowedExtensions: const ['epub', 'pdf'],
      );

      final exts = results.map((r) => r.extension).toSet();
      expect(exts, {'epub', 'pdf'});
      expect(results.length, 2);
    });

    test('默认导入全部受支持格式（含图片/音频）', () async {
      await makeFile('a.epub');
      await makeFile('b.jpg');
      await makeFile('c.mp3');

      final results = await scanner.scanDirectory(tempRoot.path);

      final exts = results.map((r) => r.extension).toSet();
      expect(exts, containsAll(['epub', 'jpg', 'mp3']));
      expect(results.length, 3);
    });

    test('不受支持的扩展名被排除', () async {
      await makeFile('a.epub');
      await makeFile('b.exe');
      await makeFile('c.log');
      await makeFile('noext');

      final results = await scanner.scanDirectory(tempRoot.path);

      // 仅 epub 命中；exe/log/noext 不受支持
      expect(results.length, 1);
      expect(results.first.extension, 'epub');
    });

    test('扩展名大小写不敏感', () async {
      await makeFile('upper.EPUB');
      await makeFile('mixed.EpUb');

      final results = await scanner.scanDirectory(tempRoot.path);

      expect(results.length, 2);
      for (final r in results) {
        expect(r.extension, 'epub');
      }
    });
  });

  group('scanDirectory — 系统目录跳过', () {
    test('跳过 node_modules / .hidden 等系统目录', () async {
      await makeFile('keep.epub');
      await makeFile(p.join('node_modules', 'skip.epub'));
      await makeFile(p.join('.hidden', 'skip2.epub'));
      await makeFile(p.join('__macosx', 'skip3.epub'));

      final results = await scanner.scanDirectory(tempRoot.path);

      expect(results.length, 1);
      expect(p.basename(results.first.filePath), 'keep.epub');
    });
  });

  group('scanDirectory — 边界情况', () {
    test('空目录返回空列表', () async {
      final results = await scanner.scanDirectory(tempRoot.path);
      expect(results, isEmpty);
    });

    test('不存在的目录返回空列表，不抛异常', () async {
      final results = await scanner.scanDirectory(
        p.join(tempRoot.path, 'does_not_exist'),
      );
      expect(results, isEmpty);
    });

    test('目录只有子目录无文件返回空列表', () async {
      await makeFile(p.join('sub', 'dummy.txt')).then((_) {});
      // 删除文件只留空子目录
      final f = io.File(p.join(tempRoot.path, 'sub', 'dummy.txt'));
      await f.delete();
      // sub 目录仍存在但为空
      final results = await scanner.scanDirectory(tempRoot.path);
      expect(results, isEmpty);
    });
  });

  group('computeFileHash', () {
    test('相同内容返回相同哈希', () async {
      final f1 = await makeFile('f1.txt', content: 'same content');
      final f2 = await makeFile('sub/f2.txt', content: 'same content');

      final h1 = await scanner.computeFileHash(f1);
      final h2 = await scanner.computeFileHash(f2);

      expect(h1, isNotNull);
      expect(h2, h1);
    });

    test('不同内容返回不同哈希', () async {
      final f1 = await makeFile('f1.txt', content: 'aaa');
      final f2 = await makeFile('f2.txt', content: 'bbb');

      final h1 = await scanner.computeFileHash(f1);
      final h2 = await scanner.computeFileHash(f2);

      expect(h1, isNot(h2));
    });

    test('哈希长度为 64（SHA256 十六进制）', () async {
      final f = await makeFile('f.txt', content: 'x');
      final h = await scanner.computeFileHash(f);
      expect(h!.length, 64);
    });

    test('不存在的文件返回 null', () async {
      final h = await scanner.computeFileHash(
        p.join(tempRoot.path, 'nope.txt'),
      );
      expect(h, isNull);
    });
  });
}
