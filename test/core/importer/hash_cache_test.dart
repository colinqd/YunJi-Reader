// HashCache 单元测试：覆盖加载/读写/刷盘/LRU/损坏容错。
import 'dart:io' as io;

import 'package:flutter_test/flutter_test.dart';

import 'package:yunji/core/importer/hash_cache.dart';

void main() {
  late io.Directory tempDir;

  setUp(() async {
    tempDir = await io.Directory.systemTemp.createTemp('hashcache_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  HashCache newCache({int maxEntries = 5000, String fileName = 'hashes.json'}) {
    return HashCache(cacheDir: tempDir.path, maxEntries: maxEntries, fileName: fileName);
  }

  group('HashCache basic', () {
    test('get 命中返回值，未命中返回 null', () {
      final cache = newCache();
      cache.put('k1', 'hash1');
      expect(cache.get('k1'), 'hash1');
      expect(cache.get('missing'), isNull);
    });

    test('get/put 维护 hit/miss 计数', () {
      final cache = newCache();
      cache.put('k1', 'h1');
      cache.get('k1'); // hit
      cache.get('k1'); // hit
      cache.get('x'); // miss
      expect(cache.hitCount, 2);
      expect(cache.missCount, 1);
    });

    test('put 相同 key 更新值并保持 dirty', () {
      final cache = newCache();
      cache.put('k1', 'v1');
      expect(cache.isDirty, isTrue);
      cache.put('k1', 'v2'); // 同 key，不新增条目
      expect(cache.length, 1);
      expect(cache.get('k1'), 'v2');
      expect(cache.isDirty, isTrue);
    });
  });

  group('HashCache persistence', () {
    test('flush 后新实例 load 能读回', () async {
      final cache = newCache();
      cache.put('k1', 'h1');
      cache.put('k2', 'h2');
      await cache.flush();
      expect(cache.isDirty, isFalse);

      // 磁盘文件存在
      expect(await io.File('${tempDir.path}/hashes.json').exists(), isTrue);

      // 新实例加载
      final cache2 = newCache();
      await cache2.load();
      expect(cache2.get('k1'), 'h1');
      expect(cache2.get('k2'), 'h2');
    });

    test('无 dirty 变更时 flush 是空操作（不写文件）', () async {
      final cache = newCache();
      await cache.flush(); // 无内容
      expect(await io.File('${tempDir.path}/hashes.json').exists(), isFalse);
    });

    test('跨实例（模拟重启）缓存命中', () async {
      final cache = newCache();
      cache.put('key|100|999', 'deadbeef');
      await cache.flush();

      final restarted = newCache();
      await restarted.load();
      expect(restarted.get('key|100|999'), 'deadbeef');
    });

    test('load 不存在的文件 → 空缓存，不抛异常', () async {
      final cache = newCache();
      await cache.load();
      expect(cache.length, 0);
    });

    test('load 损坏 JSON → 视为空缓存，不抛异常', () async {
      await io.File('${tempDir.path}/hashes.json')
          .writeAsString('{ this is not valid json');
      final cache = newCache();
      await cache.load();
      expect(cache.length, 0);
    });

    test('load 非 Map 类型（如数组）→ 空缓存', () async {
      await io.File('${tempDir.path}/hashes.json').writeAsString('[1, 2, 3]');
      final cache = newCache();
      await cache.load();
      expect(cache.length, 0);
    });

    test('load 含非法键值类型 → 跳过非法项保留合法项', () async {
      await io.File('${tempDir.path}/hashes.json').writeAsString(
        '{"good": "hash1", "bad": 123, "alsobad": null}',
      );
      final cache = newCache();
      await cache.load();
      expect(cache.get('good'), 'hash1');
      expect(cache.length, 1);
    });
  });

  group('HashCache LRU', () {
    test('超过 maxEntries 时淘汰最久未访问的条目', () {
      final cache = newCache(maxEntries: 3);
      cache.put('k1', 'v1');
      cache.put('k2', 'v2');
      cache.put('k3', 'v3');
      expect(cache.length, 3);

      cache.get('k1'); // 提升访问顺序：现在最久未访问是 k2
      cache.put('k4', 'v4'); // 超容量，淘汰 k2
      expect(cache.length, 3);
      expect(cache.get('k2'), isNull); // 被淘汰
      expect(cache.get('k1'), 'v1'); // 仍在
      expect(cache.get('k3'), 'v3');
      expect(cache.get('k4'), 'v4');
    });

    test('put 已有 key 不触发淘汰', () {
      final cache = newCache(maxEntries: 2);
      cache.put('k1', 'v1');
      cache.put('k2', 'v2');
      cache.put('k1', 'v1-updated'); // 同 key，length 仍为 2
      expect(cache.length, 2);
      expect(cache.get('k1'), 'v1-updated');
      expect(cache.get('k2'), 'v2');
    });
  });

  group('HashCache makeKey', () {
    test('路径+大小+修改时间共同决定键', () {
      final k1 = HashCache.makeKey('/a/b.txt', 100, 1000);
      final k2 = HashCache.makeKey('/a/b.txt', 100, 1000);
      final k3 = HashCache.makeKey('/a/b.txt', 200, 1000); // 大小变
      final k4 = HashCache.makeKey('/a/b.txt', 100, 2000); // 时间变
      final k5 = HashCache.makeKey('/a/c.txt', 100, 1000); // 路径变
      expect(k1, k2);
      expect(k1, isNot(k3));
      expect(k1, isNot(k4));
      expect(k1, isNot(k5));
    });
  });

  group('HashCache clear', () {
    test('clear 清空内存并删除磁盘文件', () async {
      final cache = newCache();
      cache.put('k1', 'v1');
      await cache.flush();
      expect(await io.File('${tempDir.path}/hashes.json').exists(), isTrue);

      await cache.clear();
      expect(cache.length, 0);
      expect(cache.isDirty, isFalse);
      expect(await io.File('${tempDir.path}/hashes.json').exists(), isFalse);
      expect(cache.hitCount, 0);
      expect(cache.missCount, 0);
    });
  });

  group('HashCache flush atomicity', () {
    test('flush 写临时文件后原子重命名为目标文件', () async {
      final cache = newCache();
      cache.put('k1', 'v1');
      await cache.flush();
      // 目标文件存在，临时文件已清理
      expect(await io.File('${tempDir.path}/hashes.json').exists(), isTrue);
      expect(await io.File('${tempDir.path}/hashes.json.tmp').exists(), isFalse);
    });
  });
}
