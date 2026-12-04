import 'dart:convert';
import 'dart:io' as io;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/native.dart' show NativeDatabase;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// AppDatabase also uses this same native SQLite binding.
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart';

import '../database/database.dart' show AppDatabase;

/// 导出结果：私有目录副本始终存在，另存路径可能为空（用户取消或另存失败）。
class BackupExportResult {
  const BackupExportResult({
    required this.localPath,
    required this.copiedPath,
    this.copyError,
  });

  final String localPath;
  final String? copiedPath;
  final String? copyError;
}

/// The backup contains SQLite metadata and Flutter preferences, not book files,
/// caches, custom font files, or the OS's persisted URI grants.
class BackupService {
  BackupService._(this._directory);
  static final instance = BackupService._(getApplicationDocumentsDirectory);

  @visibleForTesting
  BackupService.forDirectory(Directory directory) : _directory = (() async => directory);

  final Future<Directory> Function() _directory;
  Future<String?>? _startup;
  RandomAccessFile? _libraryLock;
  bool _busy = false;

  static const _dbName = 'read_library.db';
  static const _prefsName = 'preferences.json';
  static const _pendingName = '.restore-pending';
  static const _rollbackName = 'rollback';
  static const _dbFiles = [_dbName, '$_dbName-wal', '$_dbName-shm', '$_dbName-journal'];
  static const _maxDb = 128 * 1024 * 1024;
  static const _maxPrefs = 2 * 1024 * 1024;
  static const _maxZip = _maxDb + _maxPrefs + 1024 * 1024;

  Future<T> _exclusive<T>(Future<T> Function() work) async {
    if (_busy) throw StateError('另一个备份操作正在进行');
    _busy = true;
    try {
      return await work();
    } finally {
      _busy = false;
    }
  }

  /// 导出备份。
  ///
  /// 先把 ZIP 写入应用私有目录（一定可写），再尝试通过系统选择器另存到用户
  /// 指定位置。选择器失败时不会丢失备份，返回的路径仍可用于恢复。
  Future<BackupExportResult> exportBackup() async {
    final bytes = await buildBackup();
    final dir = await _directory();
    final timestamp =
        DateTime.now().toIso8601String().replaceAll(RegExp(r'[^0-9]'), '');
    final fileName = 'yunji_backup_$timestamp.zip';

    final localPath = p.join(dir.path, fileName);
    await File(localPath).writeAsBytes(bytes, flush: true);

    try {
      final saved = await FilePicker.saveFile(
        dialogTitle: '选择备份保存位置',
        fileName: fileName,
        bytes: bytes,
      );
      if (saved == null || saved.isEmpty) {
        // 用户取消另存：保留私有目录副本。
        return BackupExportResult(localPath: localPath, copiedPath: null);
      }
      return BackupExportResult(localPath: localPath, copiedPath: saved);
    } catch (error) {
      // 另存失败（部分系统选择器不可用）时，私有副本仍然有效。
      return BackupExportResult(
        localPath: localPath,
        copiedPath: null,
        copyError: error.toString(),
      );
    }
  }

  @visibleForTesting
  Future<Uint8List> buildBackup() => _exclusive(() async {
        final dir = await _directory();
        final prefs = await SharedPreferences.getInstance();
        final settings = _encodePreferences(_snapshotPreferences(prefs));
        final temp = await dir.createTemp('.backup-');
        try {
          final source = p.join(dir.path, _dbName);
          final target = p.join(temp.path, _dbName);
          // SQLite 必须在主 isolate 执行：sqlite3_flutter_libs 只在插件注册的
          // isolate 中覆盖动态库查找，后台 isolate 里 open() 会加载失败。
          _vacuumInto(source, target);
          // 压缩是纯 Dart，放到后台 isolate；只能传可发送数据，
          // 因此由静态方法转交，避免闭包捕获 BackupService（含 Future 字段）。
          return await _zipInIsolate(target, settings);
        } finally {
          await _cleanup(temp);
        }
      });

  static void _vacuumInto(String source, String target) {
    final db = sqlite3.open(source, mode: OpenMode.readOnly);
    try {
      db.execute('PRAGMA busy_timeout = 3000');
      final size = db.select('PRAGMA page_count').single.values.single as int;
      final pageSize = db.select('PRAGMA page_size').single.values.single as int;
      if (size * pageSize > _maxDb) throw const FormatException('书库超出备份大小上限');
      // VACUUM INTO reads a SQLite snapshot, including committed WAL pages.
      db.execute('VACUUM main INTO ?', [target]);
    } finally {
      db.dispose();
    }
  }

  /// 静态方法内联调用 [Isolate.run]，闭包只捕获两个可发送参数，
  /// 不会把 `this` 带入后台 isolate。
  static Future<Uint8List> _zipInIsolate(String dbPath, Uint8List prefs) =>
      Isolate.run(() => _zipSnapshot(dbPath, prefs));

  static Future<Uint8List> _zipSnapshot(String dbPath, Uint8List prefs) async {
    final contents = await _readBounded(File(dbPath), _maxDb);
    final archive = Archive()
      ..addFile(ArchiveFile(_dbName, contents.length, contents))
      ..addFile(ArchiveFile(_prefsName, prefs.length, prefs));
    return Uint8List.fromList(ZipEncoder().encode(archive)!);
  }

  /// Validate and stage only. This never touches the active database or prefs.
  /// A staged restore cannot be silently replaced by a second import.
  Future<void> stageRestore(String zipPath) => _exclusive(() async {
        final dir = await _directory();
        final pending = Directory(p.join(dir.path, _pendingName));
        if (await pending.exists()) throw StateError('已有待恢复备份，请重新启动应用');
        final temp = await dir.createTemp('.restore-stage-');
        try {
          final tempPath = temp.path;
          final dbPath = await _extractInIsolate(zipPath, tempPath);
          // 同导出：数据库校验只能在本 isolate 里做。
          await _validateDatabase(dbPath);
          await temp.rename(pending.path);
        } finally {
          await _cleanup(temp);
        }
      });

  static Future<String> _extractInIsolate(String zipPath, String temp) =>
      Isolate.run(() => _extract(zipPath, temp));

  static Future<String> _extract(String zipPath, String temp) async {
    final archive = _BackupZip(await _readBounded(File(zipPath), _maxZip));
    final prefs = archive.read(_prefsName, _maxPrefs);
    _decodePreferences(prefs);
    final dbFile = File(p.join(temp, _dbName));
    await dbFile.writeAsBytes(archive.read(_dbName, _maxDb), flush: true);
    await File(p.join(temp, _prefsName)).writeAsBytes(prefs, flush: true);
    return dbFile.path;
  }

  /// Call once before opening the library or starting any preferences consumer.
  /// Keep the lock for the life of the engine, not just the duration of restore.
  /// An exception means startup must not open the library.
  Future<String?> initializeAtStartup() => _startup ??= _exclusive(() async {
        final dir = await _directory();
        final lock = await File(p.join(dir.path, '.library.lock')).open(mode: FileMode.append);
        try {
          await lock.lock(FileLock.exclusive);
        } catch (_) {
          await lock.close();
          rethrow;
        }
        _libraryLock = lock;
        return _applyPending(dir);
      });

  @visibleForTesting
  Future<void> releaseLockForTest() async => _libraryLock?.close();

  static Future<String?> _applyPending(Directory dir) async {
    final pending = Directory(p.join(dir.path, _pendingName));
    if (!await pending.exists()) return null;
    final retired = Directory(p.join(dir.path, '.restore-retired'));
    await _cleanup(retired);
    final rollback = Directory(p.join(pending.path, _rollbackName));
    final prefs = await SharedPreferences.getInstance();
    if (await rollback.exists()) {
      await _restoreOriginal(dir, rollback, prefs);
      await _finish(pending, retired);
      return '上次备份恢复中断，已还原原有书库和设置。';
    }

    try {
      final dbPath = p.join(pending.path, _dbName);
      // 启动路径本来就是主 isolate，直接校验即可。
      await _validateDatabase(dbPath);
      final newPrefs = await _readPreferences(pending);
      // Publish the rollback journal as a directory rename only after every
      // original file is copied and flushed, before mutating any live state.
      final journal = await pending.createTemp('.rollback-');
      await File(p.join(journal.path, _prefsName)).writeAsBytes(
        _encodePreferences(_snapshotPreferences(prefs)), flush: true,
      );
      for (final name in _dbFiles) {
        final original = File(p.join(dir.path, name));
        if (await original.exists()) {
          await _copyFlushed(original, p.join(journal.path, name));
        }
      }
      await journal.rename(rollback.path);

      await _replacePreferences(prefs, newPrefs);
      await _replaceDatabase(dir, pending);
      await _finish(pending, retired);
      return '已恢复备份。';
    } catch (error) {
      if (await rollback.exists()) await _restoreOriginal(dir, rollback, prefs);
      await _finish(pending, retired);
      return '恢复备份失败，原有书库和设置已保留。';
    }
  }

  static Future<void> _restoreOriginal(Directory dir, Directory rollback, SharedPreferences prefs) async {
    await _replaceDatabase(dir, rollback);
    await _replacePreferences(prefs, await _readPreferences(rollback));
  }

  static Future<void> _replaceDatabase(Directory live, Directory source) async {
    // All copies are private and immutable. Keep them until commit so that
    // startup can repeat rollback after interruption at any individual rename.
    final scratch = await source.createTemp('.install-');
    try {
      for (final name in _dbFiles) {
        final candidate = File(p.join(source.path, name));
        final existing = File(p.join(live.path, name));
        if (await candidate.exists()) {
          final copy = p.join(scratch.path, name);
          await _copyFlushed(candidate, copy);
          await File(copy).rename(existing.path);
        } else if (await existing.exists()) {
          await existing.delete();
        }
      }
    } finally {
      await _cleanup(scratch);
    }
  }

  static Future<void> _finish(Directory pending, Directory retired) async {
    await pending.rename(retired.path);
    await _cleanup(retired);
  }

  static Future<void> _copyFlushed(File source, String destination) async {
    final copy = await source.copy(destination);
    final handle = await copy.open(mode: FileMode.append);
    try {
      await handle.flush();
    } finally {
      await handle.close();
    }
  }

  static Future<void> _cleanup(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException {
      // A failed cleanup must not change the commit/rollback decision.
    }
  }

  static Map<String, Object> _snapshotPreferences(SharedPreferences prefs) => {
        for (final key in prefs.getKeys()) key: prefs.get(key)!,
      };

  static Uint8List _encodePreferences(Map<String, Object> prefs) {
    final value = utf8.encode(jsonEncode(prefs));
    if (value.length > _maxPrefs) throw const FormatException('设置超出备份大小上限');
    return value;
  }

  static Future<Map<String, Object>> _readPreferences(Directory dir) async =>
      _decodePreferences(await _readBounded(File(p.join(dir.path, _prefsName)), _maxPrefs));

  static Map<String, Object> _decodePreferences(Uint8List bytes) {
    final text = utf8.decode(bytes);
    // Dart's JSON parser accepts duplicate keys. Check depth and key uniqueness
    // before decoding, so nested input cannot exhaust its stack either.
    final keys = <String>{};
    var depth = 0;
    var expectsKey = true;
    for (var i = 0; i < text.length; i++) {
      switch (text.codeUnitAt(i)) {
        case 0x22: // "
          final start = i++;
          while (i < text.length && text.codeUnitAt(i) != 0x22) {
            if (text.codeUnitAt(i) == 0x5c) i++;
            i++;
          }
          if (i >= text.length) throw const FormatException('设置 JSON 格式无效');
          if (depth == 1 && expectsKey) {
            final key = jsonDecode(text.substring(start, i + 1)) as String;
            if (!keys.add(key)) throw const FormatException('设置含重复键');
            expectsKey = false;
          }
        case 0x7b: // {
        case 0x5b: // [
          if (++depth > 2) throw const FormatException('设置 JSON 嵌套过深');
        case 0x7d: // }
        case 0x5d: // ]
          depth--;
        case 0x2c: // ,
          if (depth == 1) expectsKey = true;
      }
    }
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic>) throw const FormatException('设置必须是 JSON 对象');
    return decoded.map((key, value) {
      if (value is List && value.every((item) => item is String)) {
        return MapEntry(key, List<String>.from(value));
      }
      if (value is String || value is bool || value is int || (value is double && value.isFinite)) {
        return MapEntry(key, value as Object);
      }
      throw const FormatException('设置中存在不支持的数据类型');
    });
  }

  static Future<void> _replacePreferences(SharedPreferences prefs, Map<String, Object> values) async {
    // Each call may update the plugin cache even if persistent storage fails.
    // Reload first, then roll back every value on a failure (including new keys).
    await prefs.reload();
    for (final key in prefs.getKeys().difference(values.keys.toSet())) {
      if (!await prefs.remove(key)) throw StateError('移除旧设置失败');
    }
    for (final entry in values.entries) {
      final key = entry.key;
      final value = entry.value;
      final ok = await switch (value) {
        bool v => prefs.setBool(key, v),
        int v => prefs.setInt(key, v),
        double v => prefs.setDouble(key, v),
        String v => prefs.setString(key, v),
        List<String> v => prefs.setStringList(key, v),
        _ => throw StateError('不支持的设置类型'),
      };
      if (!ok) throw StateError('写入设置失败');
    }
  }

  static Future<Uint8List> _readBounded(File file, int maxBytes) async {
    final handle = await file.open();
    try {
      final size = await handle.length();
      if (size > maxBytes) throw const FormatException('备份文件超出大小上限');
      final bytes = await handle.read(size);
      if (bytes.length != size || (await handle.readByte()) != -1) {
        throw const FormatException('读取时文件发生变化');
      }
      return bytes;
    } finally {
      await handle.close();
    }
  }

  static Future<void> _validateDatabase(String path) async {
    final reference = sqlite3.openInMemory();
    final schema = AppDatabase.forExecutor(NativeDatabase.opened(reference, closeUnderlyingOnClose: false));
    try {
      // Build a reference with the current Drift schema, not a hard-coded copy.
      await schema.customSelect('SELECT 1').getSingle();
      final db = sqlite3.open(path, mode: OpenMode.readOnly);
      try {
        db.execute('PRAGMA trusted_schema = OFF');
        final version = db.select('PRAGMA user_version').single.values.single;
        if (version != schema.schemaVersion) {
          throw FormatException('不支持的书库版本 $version（需要 ${schema.schemaVersion}）');
        }
        final expected = _tables(reference);
        final actual = _tables(db);
        if (actual.length != expected.length || !actual.containsAll(expected)) {
          throw const FormatException('备份书库的表结构不匹配');
        }
        for (final name in expected) {
          final arg = name.replaceAll("'", "''");
          // Column order/default SQL spelling may differ in upgraded libraries.
          Set<String> columns(Database connection) => {
                for (final row in connection.select("PRAGMA table_xinfo('$arg')"))
                  jsonEncode([row['name'], row['type'], row['notnull'], row['pk'], row['hidden']]),
              };
          final wanted = columns(reference);
          final found = columns(db);
          if (wanted.length != found.length || !found.containsAll(wanted)) {
            throw const FormatException('备份书库的列结构不匹配');
          }
        }
        final integrity = db.select('PRAGMA integrity_check(1)');
        if (integrity.length != 1 || integrity.single.values.single != 'ok') {
          throw const FormatException('备份书库完整性检查失败');
        }
      } on SqliteException {
        throw const FormatException('备份书库不是有效的 SQLite 数据库');
      } finally {
        db.dispose();
      }
    } finally {
      await schema.close();
      reference.dispose();
    }
  }

  static Set<String> _tables(Database db) {
    final objects = db.select("SELECT type, name FROM sqlite_schema WHERE name NOT LIKE 'sqlite\\_%' ESCAPE '\\'");
    if (objects.any((row) => row['type'] != 'table' && row['type'] != 'index')) {
      throw const FormatException('备份书库包含不支持的数据库对象');
    }
    // Reject virtual and shadow tables even if named like a real table.
    return {
      for (final row in db.select('PRAGMA table_list'))
        if (row['type'] == 'table' && !(row['name'] as String).startsWith('sqlite_'))
          row['name'] as String,
    };
  }
}

/// Restricted ZIP profile used by the app's exporter (Store or raw Deflate,
/// two exact regular file names, no extras/data descriptor/encryption/split ZIP).
/// Validate headers before decompressing; central sizes alone are untrusted.
class _BackupZip {
  _BackupZip(this.bytes) : fields = ByteData.sublistView(bytes) {
    final end = bytes.length - 22;
    _require(end >= 0 && _u32(end) == 0x06054b50 && _u32(end + 4) == 0 &&
        _u16(end + 8) == 2 && _u16(end + 10) == 2 && _u16(end + 20) == 0);
    final central = _u32(end + 16);
    _require(central + _u32(end + 12) == end);
    var header = central;
    final ranges = <(int, int)>[];
    for (var i = 0; i < 2; i++) {
      _require(header + 46 <= end && _u32(header) == 0x02014b50);
      final flags = _u16(header + 8);
      final method = _u16(header + 10);
      final crc = _u32(header + 16);
      final compressed = _u32(header + 20);
      final size = _u32(header + 24);
      final nameLength = _u16(header + 28);
      final mode = _u32(header + 38);
      final local = _u32(header + 42);
      _require((flags & ~0x800) == 0 && (method == 0 || method == 8) &&
          _u32(header + 30) == 0 && _u16(header + 34) == 0 &&
          (mode & 0x10) == 0 && ((mode >> 28) == 0 || (mode >> 28) == 8) &&
          header + 46 + nameLength <= end && local + 30 + nameLength <= central);
      final name = ascii.decode(bytes.sublist(header + 46, header + 46 + nameLength));
      final start = local + 30 + nameLength;
      _require((name == BackupService._dbName || name == BackupService._prefsName) &&
          !_entries.containsKey(name) && start + compressed <= central &&
          _u32(local) == 0x04034b50 && _u16(local + 6) == flags &&
          _u16(local + 8) == method && _u32(local + 14) == crc &&
          _u32(local + 18) == compressed && _u32(local + 22) == size &&
          _u16(local + 26) == nameLength && _u16(local + 28) == 0 &&
          ascii.decode(bytes.sublist(local + 30, start)) == name);
      _entries[name] = (start, compressed, size, crc, method);
      ranges.add((local, start + compressed));
      header += 46 + nameLength;
    }
    ranges.sort((a, b) => a.$1.compareTo(b.$1));
    _require(header == end && ranges.first.$1 == 0 &&
        ranges.first.$2 == ranges.last.$1 && ranges.last.$2 == central);
  }

  final Uint8List bytes;
  final ByteData fields;
  final _entries = <String, (int, int, int, int, int)>{};
  int _u16(int at) => fields.getUint16(at, Endian.little);
  int _u32(int at) => fields.getUint32(at, Endian.little);

  Uint8List read(String name, int cap) {
    final (start, length, size, crc, method) = _entries[name]!;
    _require(size <= cap);
    final compressed = Uint8List.sublistView(bytes, start, start + length);
    Uint8List result;
    if (method == 0) {
      result = compressed;
    } else {
      final sink = _BoundedBytes(size);
      final decoder = io.ZLibDecoder(raw: true).startChunkedConversion(sink);
      for (var i = 0; i < length; i += 16384) {
        final end = i + 16384 < length ? i + 16384 : length;
        decoder.addSlice(compressed, i, end, false);
      }
      decoder.close();
      result = sink.bytes.takeBytes();
    }
    _require(result.length == size && getCrc32(result) == crc);
    return result;
  }

  static void _require(bool valid) {
    if (!valid) throw const FormatException('备份 ZIP 结构、大小或校验值无效');
  }
}

class _BoundedBytes extends ByteConversionSinkBase {
  _BoundedBytes(this.limit);
  final int limit;
  final bytes = BytesBuilder(copy: false);

  @override
  void add(List<int> chunk) {
    if (bytes.length + chunk.length > limit) {
      throw const FormatException('备份解压数据超出声明大小');
    }
    bytes.add(chunk);
  }

  @override
  void close() {}
}
