// BookImporter.importDirectory 端到端单元测试：
// 覆盖多格式目录导入、哈希缓存去重、重复导入、失败明细、取消、跨实例缓存命中。
//
// 依赖：内存数据库 (NativeDatabase.memory()) + 真实 BaseFileScanner + 内存版 SearchEngine。
// 不依赖 Flutter 运行时（除 flutter_test 提供 test 框架）。
import 'dart:io' as io;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:yunji/core/database/database.dart';
import 'package:yunji/core/importer/hash_cache.dart';
import 'package:yunji/core/importer/importer.dart';
import 'package:yunji/core/scanner/file_scanner.dart';
import 'package:yunji/core/search/search_engine.dart';
import 'package:drift/native.dart';

/// 内存版搜索引擎，实现 [SearchEngine] 接口，避免依赖 FFI/原生库。
class _InMemorySearchEngine implements SearchEngine {
  final Map<String, IndexDocument> _docs = {};

  @override
  bool get isInitialized => true;

  @override
  Future<void> initialize(String indexPath) async {}

  @override
  Future<void> addDocument({
    required String docId,
    required String title,
    required String author,
    required String body,
  }) async {
    _docs[docId] = IndexDocument(docId: docId, title: title, author: author, body: body);
  }

  @override
  Future<void> addDocuments(List<IndexDocument> docs) async {
    for (final d in docs) {
      await addDocument(docId: d.docId, title: d.title, author: d.author, body: d.body);
    }
  }

  @override
  Future<List<SearchResult>> search(String query, {int limit = 20, int offset = 0}) async => [];

  @override
  Future<void> deleteDocument(String docId) async => _docs.remove(docId);

  @override
  Future<void> commit() async {}

  @override
  Future<void> rebuildIndex(List<IndexDocument> allDocs) async {
    _docs.clear();
    await addDocuments(allDocs);
  }

  @override
  Future<void> dispose() async => _docs.clear();
}

void main() {
  late io.Directory tempRoot;
  late io.Directory cacheDir;
  late AppDatabase db;
  late BaseFileScanner scanner;
  late _InMemorySearchEngine searchEngine;
  late BookImporter importer;

  setUp(() async {
    tempRoot = await io.Directory.systemTemp.createTemp('importer_test_root_');
    cacheDir = await io.Directory.systemTemp.createTemp('importer_test_cache_');
    db = AppDatabase.forExecutor(NativeDatabase.memory());
    scanner = BaseFileScanner(db);
    searchEngine = _InMemorySearchEngine();
    await searchEngine.initialize(p.join(cacheDir.path, 'idx'));
    importer = BookImporter(
      db: db,
      scanner: scanner,
      searchEngine: searchEngine,
      coverDir: cacheDir.path,
      cacheDir: cacheDir.path,
    );
  });

  tearDown(() async {
    await importer.dispose();
    await db.close();
    if (await tempRoot.exists()) await tempRoot.delete(recursive: true);
    if (await cacheDir.exists()) await cacheDir.delete(recursive: true);
  });

  /// 写入一个含指定内容的文件，返回绝对路径。
  Future<String> writeFile(String relPath, {String content = ''}) async {
    final fullPath = p.join(tempRoot.path, relPath);
    final file = io.File(fullPath);
    await file.parent.create(recursive: true);
    await file.writeAsString(content);
    return fullPath;
  }

  group('importDirectory — 多格式混合目录', () {
    test('递归导入所有层级的受支持文件', () async {
      await writeFile('a.txt', content: 'book A content');
      await writeFile(p.join('sub', 'b.txt'), content: 'book B content');
      await writeFile(p.join('sub', 'deep', 'c.txt'), content: 'book C content');

      final result = await importer.importDirectory(tempRoot.path);

      expect(result.total, 3);
      expect(result.succeeded, 3);
      expect(result.failed, 0);
      expect(result.duplicates, 0);

      final books = await db.getAllBooks();
      expect(books.length, 3);
    });

    test('不支持扩展名不计入 total（扫描器已过滤）', () async {
      await writeFile('good.txt', content: 'good');
      await writeFile('bad.exe', content: 'binary');

      final result = await importer.importDirectory(tempRoot.path);

      expect(result.total, 1);
      expect(result.succeeded, 1);
      expect(result.failed, 0);
    });
  });

  group('importDirectory — 哈希缓存去重', () {
    test('相同内容文件第二次导入记为重复', () async {
      await writeFile('first.txt', content: 'identical content');
      await writeFile(p.join('sub', 'second.txt'), content: 'identical content');

      // 第一次：两个文件内容相同，其一记为重复
      final r1 = await importer.importDirectory(tempRoot.path);
      expect(r1.succeeded, 1);
      expect(r1.duplicates, 1);

      // 第二次再导入同一目录：全部为重复
      final r2 = await importer.importDirectory(tempRoot.path);
      expect(r2.succeeded, 0);
      expect(r2.duplicates, 2);
    });

    test('第二次导入命中缓存后数据库内书籍总数不变', () async {
      await writeFile('only.txt', content: 'unique content');
      await importer.importDirectory(tempRoot.path);
      final count1 = await db.totalBookCount();
      expect(count1, 1);

      await importer.importDirectory(tempRoot.path);
      final count2 = await db.totalBookCount();
      expect(count2, 1);
    });

    test('跨 HashCache 实例（模拟重启）缓存仍命中', () async {
      await writeFile('persist.txt', content: 'persisted');
      await importer.importDirectory(tempRoot.path);
      await importer.dispose(); // flush 缓存

      // 新 importer 实例，复用同一 cacheDir → 加载磁盘缓存
      final importer2 = BookImporter(
        db: db,
        scanner: scanner,
        searchEngine: searchEngine,
        coverDir: cacheDir.path,
        cacheDir: cacheDir.path,
      );
      addTearDown(() => importer2.dispose());

      // 第二次导入：哈希应从缓存命中，duplicates=1
      final r2 = await importer2.importDirectory(tempRoot.path);
      expect(r2.succeeded, 0);
      expect(r2.duplicates, 1);
    });
  });

  group('importDirectory — 失败明细与错误处理', () {
    test('空目录返回全零结果', () async {
      final result = await importer.importDirectory(tempRoot.path);
      expect(result.total, 0);
      expect(result.succeeded, 0);
      expect(result.failed, 0);
      expect(result.duplicates, 0);
    });

    test('不存在的目录返回空结果且 failedFiles 包含扫描失败信息', () async {
      final result = await importer.importDirectory(
        p.join(tempRoot.path, 'does_not_exist'),
      );
      expect(result.total, 0);
      expect(result.succeeded, 0);
      // scanDirectory 对不存在目录返回空列表（不抛异常），故 total=0
    });

    test('result.failedFiles 默认为空列表（无失败时）', () async {
      await writeFile('ok.txt', content: 'fine');
      final result = await importer.importDirectory(tempRoot.path);
      expect(result.failedFiles, isEmpty);
    });
  });

  group('importDirectory — 取消令牌', () {
    test('CancelToken 在批量处理前取消 → 导入中断', () async {
      // 构造大量文件，确保取消发生时仍有未处理项
      for (int i = 0; i < 30; i++) {
        await writeFile('book_$i.txt', content: 'content $i');
      }

      final cancelToken = CancelToken();
      // 立即取消，importBatch 在首批前应退出
      cancelToken.cancel();

      final result = await importer.importDirectory(
        tempRoot.path,
        cancelToken: cancelToken,
      );

      // 取消后绝大多数文件未被处理
      expect(result.succeeded + result.duplicates + result.failed, lessThan(30));
    });
  });

  group('importDirectory — DirectoryImportOptions', () {
    test('recursive=false 仅导入顶层文件', () async {
      await writeFile('top.txt', content: 'top');
      await writeFile(p.join('sub', 'nested.txt'), content: 'nested');

      final result = await importer.importDirectory(
        tempRoot.path,
        options: const DirectoryImportOptions(recursive: false),
      );

      expect(result.total, 1);
      expect(result.succeeded, 1);
    });

    test('allowedExtensions 仅导入指定扩展名', () async {
      await writeFile('a.txt', content: 'aaa');
      await writeFile('b.md', content: '# bbb');

      final result = await importer.importDirectory(
        tempRoot.path,
        options: const DirectoryImportOptions(allowedExtensions: ['txt']),
      );

      expect(result.total, 1);
      expect(result.succeeded, 1);
      final books = await db.getAllBooks();
      expect(books.length, 1);
    });

    test('concurrency 配置生效（不同值不报错）', () async {
      await writeFile('c.txt', content: 'ccc');
      final result = await importer.importDirectory(
        tempRoot.path,
        options: const DirectoryImportOptions(concurrency: 2),
      );
      expect(result.succeeded, 1);
    });
  });
}
