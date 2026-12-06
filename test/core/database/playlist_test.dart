import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunji/core/database/database.dart';
import 'package:yunji/core/database/tables.dart';

BooksCompanion _book(String id, BookFormat format) => BooksCompanion.insert(
      id: Value(id),
      title: 'Book $id',
      format: format,
      filePath: '$id.mp3',
      fileSize: 1,
      fileHash: id.replaceAll('-', '').padRight(64, '0'),
    );

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forExecutor(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('创建、重命名、条目统计与删除', () async {
    final playlist = await db.insertPlaylist(
      PlaylistsCompanion.insert(name: '我的歌单'),
    );
    final b1 = uuid.v4();
    final b2 = uuid.v4();
    await db.insertBook(_book(b1, BookFormat.audio));
    await db.insertBook(_book(b2, BookFormat.txt));

    await db.addBookToPlaylist(playlist.id, b1);
    await db.addBookToPlaylist(playlist.id, b2);
    // 重复添加应被忽略
    await db.addBookToPlaylist(playlist.id, b1);

    final summaries = await db.watchPlaylists().first;
    expect(summaries, hasLength(1));
    expect(summaries.single.playlist.name, '我的歌单');
    expect(summaries.single.itemCount, 2);

    await db.renamePlaylist(playlist.id, '新名字');
    final renamed = await db.watchPlaylistById(playlist.id).first;
    expect(renamed?.name, '新名字');

    await db.deletePlaylist(playlist.id);
    expect(await db.watchPlaylists().first, isEmpty);
    expect(await db.getPlaylistBooks(playlist.id), isEmpty);
  });

  test('移除与排序后队列顺序正确', () async {
    final playlist = await db.insertPlaylist(
      PlaylistsCompanion.insert(name: '队列'),
    );
    final ids = [uuid.v4(), uuid.v4(), uuid.v4()];
    for (final id in ids) {
      await db.insertBook(_book(id, BookFormat.audio));
      await db.addBookToPlaylist(playlist.id, id);
    }

    await db.reorderPlaylistItems(playlist.id, [ids[2], ids[0], ids[1]]);
    final ordered = await db.getPlaylistBooks(playlist.id);
    expect(ordered.map((b) => b.id), [ids[2], ids[0], ids[1]]);

    await db.removeBookFromPlaylist(playlist.id, ids[0]);
    final afterRemove = await db.getPlaylistBooks(playlist.id);
    expect(afterRemove.map((b) => b.id), [ids[2], ids[1]]);
  });

  test('删除书籍时同步清除播放列表条目', () async {
    final playlist = await db.insertPlaylist(
      PlaylistsCompanion.insert(name: '测试'),
    );
    final b1 = uuid.v4();
    final b2 = uuid.v4();
    await db.insertBook(_book(b1, BookFormat.audio));
    await db.insertBook(_book(b2, BookFormat.txt));
    await db.addBookToPlaylist(playlist.id, b1);
    await db.addBookToPlaylist(playlist.id, b2);

    await db.deleteBook(b1);
    final remaining = await db.getPlaylistBooks(playlist.id);
    expect(remaining.map((b) => b.id), [b2]);
  });

  test('音频播放位置可持久化', () async {
    final id = uuid.v4();
    await db.insertBook(_book(id, BookFormat.audio));

    await db.updateAudioPosition(id, 123456);
    final book = await db.getBookById(id);
    expect(book?.audioPositionMs, 123456);
  });
}
