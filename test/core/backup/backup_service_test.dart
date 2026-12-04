import 'dart:convert';
import 'dart:io' as io;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:yunji/core/backup/backup_service.dart';
import 'package:yunji/core/database/database.dart';
import 'package:yunji/core/database/tables.dart' as tables;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late io.Directory dir;
  late BackupService service;

  setUp(() async {
    dir = await io.Directory.systemTemp.createTemp('yunji-backup-test-');
    service = BackupService.forDirectory(dir);
    SharedPreferences.setMockInitialValues({
      'reader_brightness': 0.85,
      'app_locale': 'zh_CN',
      'custom_list': <String>['一', '二'],
    });
  });

  tearDown(() async {
    await service.releaseLockForTest();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<void> seedDatabase() async {
    final db = AppDatabase.forExecutor(
      NativeDatabase(io.File(p.join(dir.path, 'read_library.db'))),
    );
    await db.insertBook(BooksCompanion.insert(
      id: Value(const Uuid().v4()),
      title: '备份测试书',
      format: tables.BookFormat.txt,
      filePath: '/books/test.txt',
      fileSize: 1024,
      fileHash: 'B'.padRight(64, '0'),
    ));
    await db.close();
  }

  test('导出的备份可被暂存恢复，且包含书库与设置', () async {
    await seedDatabase();

    final bytes = await service.buildBackup();
    expect(bytes, isNotEmpty);
    // ZIP 头
    expect(bytes.sublist(0, 2), [0x50, 0x4B]);

    final zipPath = p.join(dir.path, 'backup.zip');
    await io.File(zipPath).writeAsBytes(bytes, flush: true);

    await service.stageRestore(zipPath);

    final pending = io.Directory(p.join(dir.path, '.restore-pending'));
    expect(await pending.exists(), isTrue);
    expect(await io.File(p.join(pending.path, 'read_library.db')).exists(), isTrue);

    final prefs = jsonDecode(
      utf8.decode(await io.File(p.join(pending.path, 'preferences.json')).readAsBytes()),
    ) as Map<String, dynamic>;
    expect(prefs['reader_brightness'], 0.85);
    expect(prefs['app_locale'], 'zh_CN');
    expect(prefs['custom_list'], ['一', '二']);
  });

  test('导出先写私有副本；系统选择器不可用时不丢备份', () async {
    await seedDatabase();

    // 测试环境没有 file_picker 的平台实现，正好覆盖「另存失败」回退路径。
    final result = await service.exportBackup();

    expect(io.File(result.localPath).existsSync(), isTrue);
    expect(io.File(result.localPath).lengthSync(), greaterThan(0));
    expect(result.copiedPath, isNull);
    expect(result.copyError, isNotNull);

    // 私有副本可以直接用于恢复。
    await service.stageRestore(result.localPath);
    expect(
      await io.Directory(p.join(dir.path, '.restore-pending')).exists(),
      isTrue,
    );
  });

  test('拒绝非 ZIP 内容且不产生暂存目录', () async {
    await seedDatabase();
    final bad = p.join(dir.path, 'bad.zip');
    await io.File(bad).writeAsBytes(utf8.encode('not a zip'), flush: true);

    await expectLater(service.stageRestore(bad), throwsA(isA<FormatException>()));
    expect(
      await io.Directory(p.join(dir.path, '.restore-pending')).exists(),
      isFalse,
    );
  });

  test('已有暂存恢复时拒绝再次导入', () async {
    await seedDatabase();
    final bytes = await service.buildBackup();
    final zipPath = p.join(dir.path, 'backup.zip');
    await io.File(zipPath).writeAsBytes(bytes, flush: true);
    await service.stageRestore(zipPath);

    await expectLater(service.stageRestore(zipPath), throwsA(isA<StateError>()));
  });
}
