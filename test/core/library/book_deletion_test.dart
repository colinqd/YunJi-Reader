import 'dart:io' as io;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunji/core/database/database.dart';
import 'package:yunji/core/database/tables.dart';
import 'package:yunji/core/library/book_deletion.dart';
import 'package:yunji/models/book.dart' show BookUiModel;

BooksCompanion _book(String id, {required String filePath}) =>
    BooksCompanion.insert(
      id: Value(id),
      title: 'Book $id',
      format: BookFormat.audio,
      filePath: filePath,
      fileSize: 1,
      fileHash: id.replaceAll('-', '').padRight(64, '0'),
    );

Future<BookUiModel> _model(AppDatabase db, String id) async {
  return BookUiModel.fromTable((await db.getBookById(id))!);
}

void main() {
  late AppDatabase db;
  late io.Directory temp;

  setUp(() async {
    db = AppDatabase.forExecutor(NativeDatabase.memory());
    temp = await io.Directory.systemTemp.createTemp('yunji-delete-');
  });

  tearDown(() async {
    await db.close();
    if (await temp.exists()) {
      await temp.delete(recursive: true);
    }
  });

  test('仅删除记录时保留本地文件', () async {
    final id = uuid.v4();
    final file = io.File('${temp.path}/keep.mp3');
    await file.writeAsBytes([1, 2, 3]);
    await db.insertBook(_book(id, filePath: file.path));

    final result = await deleteBooksPermanently(db, [await _model(db, id)]);

    expect(result.deletedRecords, 1);
    expect(result.deletedFiles, 0);
    expect(await file.exists(), isTrue);
    expect(await db.getBookById(id), isNull);
  });

  test('勾选删除本地文件时删除磁盘文件并对路径去重', () async {
    final id1 = uuid.v4();
    final id2 = uuid.v4();
    final file = io.File('${temp.path}/shared.mp3');
    await file.writeAsBytes([1, 2, 3]);
    await db.insertBook(_book(id1, filePath: file.path));
    await db.insertBook(_book(id2, filePath: file.path));

    final result = await deleteBooksPermanently(db, [
      await _model(db, id1),
      await _model(db, id2),
    ], deleteLocalFiles: true);

    expect(result.deletedRecords, 2);
    expect(result.deletedFiles, 1);
    expect(result.failedFiles, 0);
    expect(await file.exists(), isFalse);
    expect(await db.getBookById(id1), isNull);
    expect(await db.getBookById(id2), isNull);
  });

  test('文件不存在时不影响记录删除', () async {
    final id = uuid.v4();
    await db.insertBook(_book(id, filePath: '${temp.path}/missing.mp3'));

    final result = await deleteBooksPermanently(db, [
      await _model(db, id),
    ], deleteLocalFiles: true);

    expect(result.deletedRecords, 1);
    expect(result.deletedFiles, 0);
    expect(result.failedFiles, 0);
    expect(await db.getBookById(id), isNull);
  });

  test('删除书籍同时清除播放列表条目', () async {
    final id = uuid.v4();
    await db.insertBook(_book(id, filePath: '${temp.path}/a.mp3'));
    final playlist = await db.insertPlaylist(
      PlaylistsCompanion.insert(name: '测试列表'),
    );
    await db.addBookToPlaylist(playlist.id, id);

    await deleteBooksPermanently(db, [await _model(db, id)]);

    expect(await db.getPlaylistBooks(playlist.id), isEmpty);
  });
}
