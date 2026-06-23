import 'dart:async';
import 'dart:convert' show json;
import 'dart:io' as io;

import 'package:logging/logging.dart';

final _logger = Logger('HashCache');

/// 持久化的文件哈希缓存。
///
/// 用途：避免对未修改文件重复计算 SHA256。缓存键由
/// 「文件路径 + 文件大小 + 最后修改时间」三部分组成（见 [makeKey]），
/// 文件被替换或修改后键随之改变，自动失效，无需手动清理。
///
/// 持久化格式：单个 JSON 文件（`hashes.json`），位于构造时传入的缓存目录下。
/// 写入采用「写临时文件 → 原子重命名」策略，防止中途崩溃损坏缓存。
///
/// 内存有上限保护：超过 [maxEntries] 时按 LRU（最近最少访问）淘汰。
class HashCache {
  HashCache({
    required String cacheDir,
    int maxEntries = 5000,
    String fileName = 'hashes.json',
  })  : _cacheDir = cacheDir,
        _maxEntries = maxEntries,
        _fileName = fileName;

  final String _cacheDir;
  final int _maxEntries;
  final String _fileName;

  /// 顺序保证的 LRU 容器：先插入/较早访问的条目排在前。
  /// 使用 [LinkedHashMap]（`accessOrder: true` 不存在于 Dart 标准库，
  /// 故手动在 [get] 命中后 remove+put 实现访问顺序）。
  final Map<String, String> _entries = {};

  /// 是否有待写盘的变更。
  bool _dirty = false;

  /// 记录上次 [load] 的累计命中数，便于观测缓存效果。
  int hitCount = 0;
  int missCount = 0;

  String get _filePath => io.File(_filePathOf(_cacheDir, _fileName)).path;

  /// 构造缓存键。文件大小与修改时间参与键，文件内容变化即失效。
  static String makeKey(String absolutePath, int fileSize, int mtimeMillis) {
    return '$absolutePath|$fileSize|$mtimeMillis';
  }

  /// 从磁盘加载缓存。文件不存在或损坏时视为空缓存，不抛异常。
  Future<void> load() async {
    _entries.clear();
    _dirty = false;
    try {
      final file = io.File(_filePath);
      if (!await file.exists()) return;

      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return;

      final decoded = json.decode(raw);
      if (decoded is! Map) return;

      for (final entry in decoded.entries) {
        if (entry.key is String && entry.value is String) {
          _entries[entry.key as String] = entry.value as String;
        }
      }
      _logger.fine('HashCache loaded ${_entries.length} entries from $_filePath');
    } catch (e) {
      // 损坏的缓存直接丢弃，下次 flush 会覆盖写一份新的。
      _logger.warning('HashCache load failed, starting empty: $e');
      _entries.clear();
    }
  }

  /// 查询缓存。命中会提升该条目的 LRU 顺序。
  String? get(String key) {
    final value = _entries.remove(key);
    if (value != null) {
      _entries[key] = value; // 重新插入到末尾，标记为最近访问
      hitCount++;
      return value;
    }
    missCount++;
    return null;
  }

  /// 写入缓存并标记 dirty。超过容量时按 LRU 淘汰最早的条目。
  void put(String key, String hash) {
    final existed = _entries.containsKey(key);
    if (existed) {
      _entries.remove(key);
    }
    _entries[key] = hash;
    _dirty = true;

    // LRU 淘汰：仅在插入新条目且超容量时进行。
    if (!existed) {
      _evictIfNeeded();
    }
  }

  void _evictIfNeeded() {
    while (_entries.length > _maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  /// 当前内存中条目数（测试与诊断用）。
  int get length => _entries.length;

  /// 是否存在未落盘的变更。
  bool get isDirty => _dirty;

  /// 将变更刷盘。无 dirty 变更时为空操作。
  /// 写入失败只记录日志、不抛异常——缓存丢失不影响正确性，
  /// 顶多下次导入多算几次哈希。
  Future<void> flush() async {
    if (!_dirty) return;

    try {
      final dir = io.Directory(_cacheDir);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      final tmpFile = io.File('$_filePath.tmp');

      final encoded = json.encode(_entries);
      await tmpFile.writeAsString(encoded, flush: true);

      // 原子替换：rename tmp -> final。大多数平台是原子的；
      // Windows 上 File.rename 会覆盖目标。
      await tmpFile.rename(_filePath);

      _dirty = false;
      _logger.fine('HashCache flushed ${_entries.length} entries');
    } catch (e, st) {
      _logger.warning('HashCache flush failed: $e\n$st');
      // 保留 _dirty=true，下次再尝试。
    }
  }

  /// 清空缓存并删除磁盘文件（测试与重置用）。
  Future<void> clear() async {
    _entries.clear();
    _dirty = false;
    hitCount = 0;
    missCount = 0;
    try {
      final file = io.File(_filePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  static String _filePathOf(String cacheDir, String fileName) {
    // 用简单的字符串拼接而非 path 包，避免在本文件引入额外依赖。
    final sep = cacheDir.endsWith('/') || cacheDir.endsWith('\\') ? '' : '/';
    return '$cacheDir$sep$fileName';
  }
}
