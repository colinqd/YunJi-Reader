import 'dart:async';
import 'dart:io' as io;

import 'package:drift/drift.dart' show Value, Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:yunji/core/database/database.dart';
import 'package:yunji/core/database/tables.dart';

BooksCompanion _book(String id, {DateTime? at, String? sessionId}) =>
    BooksCompanion.insert(
      id: Value(id),
      title: 'Book $id',
      format: BookFormat.txt,
      filePath: '$id.txt',
      fileSize: 12,
      fileHash: id.replaceAll('-', '').padRight(64, '0'),
      addedAt: Value.absentIfNull(at),
      importSessionId: Value.absentIfNull(sessionId),
    );

void main() {
  test('旧书架迁移保留成员，迁移出错后可以在同一旧库重试', () async {
    final root = await io.Directory.systemTemp.createTemp('shelf_migration_');
    addTearDown(() => root.delete(recursive: true));
    final file = io.File(p.join(root.path, 'legacy.db'));
    final bookId = uuid.v4();
    final linkedDir = uuid.v4();
    final defaultShelf = uuid.v4();
    final linkedShelf = uuid.v4();
    final orphanShelf = uuid.v4();
    final seed = AppDatabase.forExecutor(NativeDatabase(file));
    await seed.insertBook(_book(bookId));
    await seed.insertDirectory(DirectoriesCompanion.insert(
      id: Value(linkedDir), name: '已有目录',
    ));
    await seed.close();

    final raw = sqlite3.open(file.path);
    raw.execute('DROP TABLE directory_books');
    raw.execute('DROP TABLE reading_sessions');
    raw.execute('''CREATE TABLE bookshelves (
      id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, directory_id TEXT,
      sort_order INTEGER NOT NULL, created_at INTEGER NOT NULL,
      description TEXT, icon_color TEXT,
      FOREIGN KEY(directory_id) REFERENCES directories(id) ON DELETE SET NULL
    )''');
    raw.execute('''CREATE TABLE bookshelf_books (
      bookshelf_id TEXT NOT NULL, book_id TEXT NOT NULL,
      sort_order INTEGER NOT NULL, added_at INTEGER NOT NULL,
      PRIMARY KEY (bookshelf_id, book_id),
      FOREIGN KEY(bookshelf_id) REFERENCES bookshelves(id) ON DELETE CASCADE,
      FOREIGN KEY(book_id) REFERENCES books(id) ON DELETE CASCADE
    )''');
    for (final (id, name, directory) in [
      (defaultShelf, '默认书架', null),
      (linkedShelf, '挂载书架', linkedDir),
      (orphanShelf, '失效目录书架', uuid.v4()),
    ]) {
      raw.execute('INSERT INTO bookshelves VALUES (?, ?, ?, 9, 123, ?, NULL)',
          [id, name, directory, '旧描述']);
      raw.execute('INSERT INTO bookshelf_books VALUES (?, ?, 7, 456)',
          [id, bookId]);
    }
    raw.execute('INSERT INTO bookshelf_books VALUES (?, ?, 0, 0)',
        [defaultShelf, uuid.v4()]);
    raw.execute('''CREATE TRIGGER fail_migration BEFORE INSERT ON directories
      BEGIN SELECT RAISE(ABORT, 'migration test failure'); END''');
    raw.userVersion = 2;
    raw.dispose();

    final broken = AppDatabase.forExecutor(NativeDatabase(file));
    await expectLater(broken.getAllBooks(), throwsA(isA<SqliteException>()));
    await broken.close();
    final retry = sqlite3.open(file.path);
    expect(retry.userVersion, 2);
    expect(retry.select("SELECT name FROM sqlite_master WHERE name IN ('directory_books', 'reading_sessions')"), isEmpty);
    expect(retry.select('SELECT * FROM bookshelf_books'), hasLength(4));
    retry.execute('DROP TRIGGER fail_migration');
    retry.dispose();

    final db = AppDatabase.forExecutor(NativeDatabase(file));
    addTearDown(db.close);
    final dirs = await db.getRootDirectories();
    expect(dirs.map((dir) => dir.name),
        unorderedEquals(['已有目录', '默认书架', '失效目录书架']));
    expect(dirs.singleWhere((dir) => dir.name == '默认书架').description, '旧描述');
    final rows = await db.select(db.directoryBooks).get();
    expect(rows, hasLength(3));
    expect(rows.map((row) => row.directoryId), unorderedEquals(dirs.map((dir) => dir.id)));
    expect(rows.every((row) => row.sortOrder == 7 && row.bookId == bookId), isTrue);
    expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
  });

  test('v4 升级清理孤儿并启用外键；写入非法关联失败', () async {
    final root = await io.Directory.systemTemp.createTemp('orphan_migration_');
    addTearDown(() => root.delete(recursive: true));
    final file = io.File(p.join(root.path, 'v4.db'));
    final bookId = uuid.v4();
    final missing = uuid.v4();
    final child = uuid.v4();
    final seed = AppDatabase.forExecutor(NativeDatabase(file));
    await seed.insertBook(_book(bookId));
    await seed.insertDirectory(DirectoriesCompanion.insert(
      id: Value(child), name: '保留目录', parentId: Value(missing),
    ));
    await seed.close();

    final raw = sqlite3.open(file.path);
    raw.execute('PRAGMA foreign_keys = OFF');
    raw.execute('INSERT INTO directory_books (directory_id, book_id) VALUES (?, ?)', [missing, bookId]);
    raw.execute('INSERT INTO directory_books (directory_id, book_id) VALUES (?, ?)', [child, missing]);
    raw.execute('INSERT INTO book_tags (book_id, tag_id) VALUES (?, ?)', [bookId, missing]);
    raw.execute('INSERT INTO reading_sessions (id, book_id, started_at) VALUES (?, ?, 0)', [uuid.v4(), missing]);
    raw.userVersion = 4;
    raw.dispose();

    final db = AppDatabase.forExecutor(NativeDatabase(file));
    addTearDown(db.close);
    expect((await db.customSelect('PRAGMA foreign_keys').getSingle()).read<int>('foreign_keys'), 1);
    expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    expect(await db.getClassifiedBookIds(), isEmpty);
    expect((await db.getRootDirectories()).single.id, child);
    await expectLater(db.addBookToDirectory(missing, bookId), throwsA(isA<SqliteException>()));
    await db.addBookToDirectory(child, bookId);
    await db.insertReadingSession(bookId: bookId);
    expect(await db.deleteBook(bookId), 1);
    expect(await db.select(db.directoryBooks).get(), isEmpty);
    expect(await db.select(db.readingSessions).get(), isEmpty);
  });

  test('旧历史与撤销使用同一范围，且数据库故障会回滚整个批次', () async {
    final db = AppDatabase.forExecutor(NativeDatabase.memory());
    addTearDown(db.close);
    final first = uuid.v4();
    final second = uuid.v4();
    final third = uuid.v4();
    final time = DateTime(2024, 2, 1, 12);
    await db.insertBook(_book(first, at: time));
    await db.insertBook(_book(second, at: time.subtract(const Duration(minutes: 6))));
    await db.insertBook(_book(third, at: time.subtract(const Duration(minutes: 12))));
    final bookmark = await db.createBookmark(bookId: first, position: 0.25);
    final highlight = await db.createHighlight(bookId: first, textContent: '示例');
    final tag = await db.insertTagReturning(TagsCompanion.insert(name: '验收'));
    expect([bookmark.id.length, highlight.id.length, tag.id.length], [36, 36, 36]);
    expect(await db.getBookmarkById(bookmark.id), bookmark);
    expect(await db.getHighlightById(highlight.id), highlight);
    expect(await db.getTagById(tag.id), tag);
    await db.addTagToBook(tag.id, first);

    final batch = (await db.getImportBatches()).first;
    expect(batch.bookIds, [first, second]);
    expect((await db.getBooksByImportBatch(time)).map((book) => book.id),
        unorderedEquals(batch.bookIds));
    await db.customStatement('''CREATE TRIGGER fail_undo BEFORE DELETE ON books
        WHEN OLD.id = '$second' BEGIN SELECT RAISE(ABORT, 'undo test failure'); END''');
    await expectLater(db.undoImportBatch(batch), throwsA(isA<SqliteException>()));
    expect(await db.totalBookCount(), 3);
    expect(await db.getBookmarkById(bookmark.id), bookmark);
    expect(await db.getTagsForBook(first), [tag]);
    await db.customStatement('DROP TRIGGER fail_undo');
    expect(await db.undoImportBatch(batch), [first, second]);
    expect((await db.getAllBooks()).single.id, third);
  });

  test('同秒会话可区分，撤销不纳入确认后新添加的书', () async {
    final db = AppDatabase.forExecutor(NativeDatabase.memory());
    addTearDown(db.close);
    final a = uuid.v4();
    final b = uuid.v4();
    final aBookId = uuid.v4();
    final bBookId = uuid.v4();
    final laterBookId = uuid.v4();
    final sameTime = DateTime(2024, 2, 1, 12);
    await db.insertBook(_book(aBookId, at: sameTime, sessionId: a));
    await db.insertBook(_book(bBookId, at: sameTime, sessionId: b));
    final batches = await db.getImportBatches();
    expect(batches.map((batch) => batch.sessionId), unorderedEquals([a, b]));
    expect(await db.getBooksByImportBatch(sameTime), isEmpty);
    await db.insertBook(_book(laterBookId, at: sameTime, sessionId: a));
    expect(await db.undoImportBatch(batches.singleWhere((batch) => batch.sessionId == a)), [aBookId]);
    expect((await db.getAllBooks()).map((book) => book.id), unorderedEquals([bBookId, laterBookId]));
  });

  test('未分类流在仅修改关系时更新，移动保留其他关联', () async {
    final db = AppDatabase.forExecutor(NativeDatabase.memory());
    addTearDown(db.close);
    final bookId = uuid.v4();
    await db.insertBook(_book(bookId));
    final source = await db.insertDirectory(DirectoriesCompanion.insert(name: '来源'));
    final other = await db.insertDirectory(DirectoriesCompanion.insert(name: '其他'));
    final target = await db.insertDirectory(DirectoriesCompanion.insert(name: '目标'));
    final stream = StreamIterator(db.watchUnclassifiedBooks());
    addTearDown(stream.cancel);
    expect(await stream.moveNext(), isTrue);
    expect(stream.current.single.id, bookId);
    final next = stream.moveNext();
    await db.addBookToDirectory(source.id, bookId);
    expect(await next, isTrue);
    expect(stream.current, isEmpty);
    await db.addBookToDirectory(other.id, bookId);
    await db.addBookToDirectory(target.id, bookId);
    await db.moveBooksToDirectory([bookId], sourceDirectoryId: source.id, targetDirectoryId: target.id);
    expect(await db.getDirectoriesForBook(bookId), unorderedEquals([target.id, other.id]));
    await db.deleteDirectoryWithContents(target.id);
    await db.deleteDirectoryWithContents(other.id);
    expect(await db.getClassifiedBookIds(), isEmpty);
    expect(await db.totalBookCount(), 1);
  });

  test('阅读区间不重复统计午夜，订阅会话变化', () async {
    final db = AppDatabase.forExecutor(NativeDatabase.memory());
    addTearDown(db.close);
    final bookId = uuid.v4();
    await db.insertBook(_book(bookId));
    final yesterday = DateTime(2024, 2, 1);
    final midnight = DateTime(2024, 2, 2);
    final changes = StreamIterator(db.watchReadingStatsChanges(includeBooks: false));
    addTearDown(changes.cancel);
    expect(await changes.moveNext(), isTrue);
    final next = changes.moveNext();
    final sessionId = await db.insertReadingSession(bookId: bookId, startedAt: midnight);
    expect(await next, isTrue);
    await db.customUpdate('UPDATE reading_sessions SET pages_read = 3 WHERE id = ?',
        variables: [Variable(sessionId)]);
    expect((await db.getDailyReadingStats(yesterday)).totalPages, 0);
    expect((await db.getDailyReadingStats(midnight)).totalPages, 3);
  });
}
