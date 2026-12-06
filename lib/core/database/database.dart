import 'dart:async';
import 'dart:io' show File, Platform;

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart' show getApplicationDocumentsDirectory;
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'tables.dart';
import 'tables.dart' as tables;

part 'database.g.dart';

/// 导入历史的确认快照。旧记录没有会话 ID，按时间兼容分组。
final class ImportBatch {
  ImportBatch._(this.batchTime, this.sessionId, List<Book> books)
      : bookIds = List.unmodifiable(books.map((book) => book.id)),
        totalSize = books.fold(0, (sum, book) => sum + book.fileSize);

  final DateTime batchTime;
  final String? sessionId;
  final List<String> bookIds;
  final int totalSize;
  int get bookCount => bookIds.length;
}

/// 播放列表概要：列表本身 + 条目数量
final class PlaylistSummary {
  final Playlist playlist;
  final int itemCount;

  const PlaylistSummary({required this.playlist, required this.itemCount});
}

@DriftDatabase(
  tables: [
    Books,
    Directories,
    DirectoryBooks,
    Tags,
    BookTags,
    Bookmarks,
    Highlights,
    ReadingSessions,
    ScanHistory,
    ImportSessions,
    SearchCache,
    WatchedDirectories,
    Playlists,
    PlaylistItems,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase._(super.executor);

  /// 测试/注入用公开构造函数：直接传入 [QueryExecutor]，
  /// 绕过单例路径。测试可用 `NativeDatabase.memory()` 注入内存数据库。
  ///
  /// 生产代码仍应使用 [getInstance]。
  AppDatabase.forExecutor(super.executor);

  static AppDatabase? _instance;
  static Future<AppDatabase>? _pending;

  static Future<AppDatabase> getInstance() {
    if (_instance != null) return Future.value(_instance!);
    // 单次 in-flight 共享：避免并发首次调用时多次打开数据库
    return _pending ??= _open().then((db) {
      _instance = db;
      _pending = null;
      return db;
    });
  }

  static Future<AppDatabase> _open() async {
    final dbDir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(dbDir.path, 'read_library.db');

    if (Platform.isAndroid) {
      // sqlite3_flutter_libs 已在 Android 上注入 .so；这里只触发一次加载，
      // 不调用可能不存在的 ensureInitialized（该 API 在新版 sqlite3 已变）。
      // 访问 sqlite3.version() 可强制惰性加载。
      sqlite3.version;
    }

    final executor = NativeDatabase(
      File(dbPath),
      logStatements: false,
    );

    return AppDatabase._(executor);
  }

  @override
  int get schemaVersion => 6;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) => m.createAll(),
        onUpgrade: (Migrator m, int from, int to) async {
          await customStatement('PRAGMA foreign_keys = OFF');
          await transaction(() async {
            if (from < 2) {
              await m.addColumn(books, books.txtEncoding);
            }
            if (from < 3) {
              await m.createTable(readingSessions);
            }
            if (from < 4) {
              await _migrateLegacyShelves(m);
            }
            if (from < 5) {
              await _repairOrphans();
            }
            if (from < 6) {
              await m.createTable(playlists);
              await m.createTable(playlistItems);
              // 兼容由新版本建库后回退版本号的旧库，避免重复加列。
              final columns = await customSelect('PRAGMA table_info(books)').get();
              final hasAudioPosition = columns.any(
                (row) => row.read<String>('name') == 'audio_position_ms',
              );
              if (!hasAudioPosition) {
                await m.addColumn(books, books.audioPositionMs);
              }
            }
            if ((await customSelect('PRAGMA foreign_key_check').get()).isNotEmpty) {
              throw StateError('Foreign key check failed during database migration');
            }
          });
        },
        beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
      );

  Future<void> _migrateLegacyShelves(Migrator m) async {
    await m.createTable(directoryBooks);
    // 无有效目录的书架提升为根目录；使用新 UUID 避免与旧目录主键冲突。
    final shelves = await customSelect('''
      SELECT s.id FROM bookshelves s
      WHERE NOT EXISTS (SELECT 1 FROM directories d WHERE d.id = s.directory_id)
    ''').get();
    for (final shelf in shelves) {
      final shelfId = shelf.read<String>('id');
      final directoryId = uuid.v4();
      await customStatement('''
        INSERT INTO directories (id, name, sort_order, created_at, description)
        SELECT ?, name, sort_order, created_at, description FROM bookshelves WHERE id = ?
      ''', [directoryId, shelfId]);
      await customStatement(
        'UPDATE bookshelves SET directory_id = ? WHERE id = ?',
        [directoryId, shelfId],
      );
    }
    await customStatement('''
      INSERT INTO directory_books (directory_id, book_id, sort_order, added_at)
      SELECT s.directory_id, bb.book_id, bb.sort_order, bb.added_at
      FROM bookshelf_books bb
      JOIN bookshelves s ON s.id = bb.bookshelf_id
      JOIN books b ON b.id = bb.book_id
      ORDER BY bb.sort_order, bb.added_at, bb.bookshelf_id
      ON CONFLICT(directory_id, book_id) DO NOTHING
    ''');
    await m.deleteTable('bookshelf_books');
    await m.deleteTable('bookshelves');
  }

  Future<void> _repairOrphans() async {
    await customStatement('''
      DELETE FROM directory_books
      WHERE directory_id NOT IN (SELECT id FROM directories)
    ''');
    await customStatement('''
      DELETE FROM book_tags WHERE tag_id NOT IN (SELECT id FROM tags)
    ''');
    for (final table in <TableInfo>[
      directoryBooks, bookTags, bookmarks, highlights, readingSessions,
    ]) {
      await customStatement(
        'DELETE FROM ${table.actualTableName} WHERE book_id NOT IN (SELECT id FROM books)',
      );
    }
    // parent_id 没有声明外键。保留有数据的子目录，将其提升为根目录。
    await customStatement('''
      UPDATE directories SET parent_id = NULL
      WHERE parent_id NOT IN (SELECT id FROM directories)
    ''');
  }

  // ==================== Book Queries ====================

  Future<List<Book>> getAllBooks({int? limit, int? offset}) {
    final q = select(books);
    if (limit != null) q.limit(limit, offset: offset);
    return q.get();
  }

  Future<Book?> getBookById(String id) {
    return (select(books)..where((b) => b.id.equals(id))).getSingleOrNull();
  }

  Future<Book?> getBookByHash(String hash) {
    return (select(books)..where((b) => b.fileHash.equals(hash))).getSingleOrNull();
  }

  Future<List<Book>> searchBooksByTitle(String query) {
    return (select(books)..where((b) => b.title.like('%$query%'))).get();
  }

  Future<List<Book>> searchBooksByAuthor(String query) {
    return (select(books)..where((b) => b.author.like('%$query%'))).get();
  }

  Future<List<Book>> getRecentBooks({int limit = 20}) {
    return (select(books)
          ..orderBy([(b) => OrderingTerm.desc(b.lastReadAt)])
          ..limit(limit))
        .get();
  }

  Future<List<Book>> getFavoriteBooks() {
    return (select(books)..where((b) => b.isFavorite.equals(true))).get();
  }

  Future<int> insertBook(BooksCompanion book) {
    return into(books).insertOnConflictUpdate(book);
  }

  Future<void> updateBookProgress(String bookId, int currentPage, double progress) {
    return (update(books)
          ..where((b) => b.id.equals(bookId)))
        .write(BooksCompanion(
      currentPage: Value(currentPage),
      readingProgress: Value(progress),
      lastReadAt: Value(DateTime.now()),
    ));
  }

  /// 更新 TXT 书籍的编码选择（用户手动指定时调用）
  Future<void> updateBookTxtEncoding(String bookId, String? encoding) {
    return (update(books)..where((b) => b.id.equals(bookId)))
        .write(BooksCompanion(txtEncoding: Value(encoding)));
  }

  /// 递增阅读次数(打开书籍时调用)
  Future<void> incrementReadCount(String bookId) async {
    final book = await getBookById(bookId);
    if (book == null) return;
    await (update(books)..where((b) => b.id.equals(bookId))).write(
      BooksCompanion(readCount: Value(book.readCount + 1)),
    );
  }

  /// 切换收藏状态
  Future<void> toggleFavorite(String bookId) async {
    final book = await getBookById(bookId);
    if (book == null) return;
    await (update(books)..where((b) => b.id.equals(bookId))).write(
      BooksCompanion(isFavorite: Value(!book.isFavorite)),
    );
  }

  Selectable<String> _classifiedBookIds() => customSelect(
        'SELECT DISTINCT book_id FROM directory_books',
        readsFrom: {directoryBooks},
      ).map((row) => row.read<String>('book_id'));

  Future<Set<String>> getClassifiedBookIds() async =>
      (await _classifiedBookIds().get()).toSet();

  Stream<Set<String>> watchClassifiedBookIds() =>
      _classifiedBookIds().watch().map((ids) => ids.toSet());

  Stream<List<Book>> watchUnclassifiedBooks() => (select(books)
        ..where((b) => notExistsQuery(selectOnly(directoryBooks)
          ..addColumns([directoryBooks.bookId])
          ..where(directoryBooks.bookId.equalsExp(b.id)))))
      .watch();

  /// 设置收藏状态（批量场景下保证可预测的最终状态）
  Future<void> setFavorite(String bookId, bool value) async {
    await (update(books)..where((b) => b.id.equals(bookId)))
        .write(BooksCompanion(isFavorite: Value(value)));
  }

  /// 更新书籍元数据
  Future<void> updateBookMetadata(String bookId, {
    String? title,
    String? author,
    String? description,
    String? publisher,
    String? isbn,
    int? rating,
  }) {
    final companion = BooksCompanion(
      title: title != null ? Value(title) : const Value.absent(),
      author: author != null ? Value(author) : const Value.absent(),
      description: description != null ? Value(description) : const Value.absent(),
      publisher: publisher != null ? Value(publisher) : const Value.absent(),
      isbn: isbn != null ? Value(isbn) : const Value.absent(),
      rating: rating != null ? Value(rating) : const Value.absent(),
      modifiedAt: Value(DateTime.now()),
    );
    return (update(books)..where((b) => b.id.equals(bookId))).write(companion);
  }

  /// 更新书籍文件路径（缓存文件被清理后重新缓存时使用）
  Future<void> updateBookFilePath(String bookId, String newFilePath) {
    return (update(books)..where((b) => b.id.equals(bookId)))
        .write(BooksCompanion(filePath: Value(newFilePath)));
  }

  /// 更新书籍的原始 content:// URI（用于缓存失效后重新读取）
  Future<void> updateBookFileUri(String bookId, String newFileUri) {
    return (update(books)..where((b) => b.id.equals(bookId)))
        .write(BooksCompanion(fileUri: Value(newFileUri)));
  }

  /// 获取排序后的书籍列表
  Future<List<Book>> getSortedBooks(String sortBy, {bool ascending = true}) {
    final q = select(books);
    switch (sortBy) {
      case 'title':
        q.orderBy([(b) => OrderingTerm.asc(b.title)]);
      case 'author':
        q.orderBy([(b) => OrderingTerm.asc(b.author)]);
      case 'recent':
        q.orderBy([(b) => OrderingTerm.desc(b.lastReadAt)]);
      case 'added':
        q.orderBy([(b) => OrderingTerm.desc(b.addedAt)]);
      default:
        q.orderBy([(b) => OrderingTerm.desc(b.addedAt)]);
    }
    return q.get();
  }

  Future<int> deleteBook(String bookId) => transaction(() => _deleteBook(bookId));

  Future<int> _deleteBook(String bookId) async {
    // 显式删除以通知订阅关联表的 Drift 查询；FK 仍保护其他删除路径。
    await (delete(bookmarks)..where((b) => b.bookId.equals(bookId))).go();
    await (delete(highlights)..where((h) => h.bookId.equals(bookId))).go();
    await (delete(bookTags)..where((bt) => bt.bookId.equals(bookId))).go();
    await (delete(directoryBooks)..where((db) => db.bookId.equals(bookId))).go();
    await (delete(playlistItems)..where((pi) => pi.bookId.equals(bookId))).go();
    await (delete(readingSessions)..where((s) => s.bookId.equals(bookId))).go();
    return (delete(books)..where((b) => b.id.equals(bookId))).go();
  }

  /// 获取所有重复文件（按 fileHash 分组，返回 hash 对应的书籍列表）
  /// 仅返回有 2 本及以上书籍的 hash 组
  Future<Map<String, List<Book>>> getDuplicateBooks() async {
    // 1. 查询每个 hash 的计数
    final hashCounts = await customSelect(
      'SELECT file_hash AS h, COUNT(*) AS cnt FROM books '
      'WHERE file_hash IS NOT NULL GROUP BY file_hash HAVING COUNT(*) > 1',
    ).get();
    if (hashCounts.isEmpty) return {};

    // 2. 按批次查询每个 hash 下的所有书籍
    final result = <String, List<Book>>{};
    for (final row in hashCounts) {
      final hash = row.read<String>('h');
      final bookList = await (select(books)
            ..where((b) => b.fileHash.equals(hash))
            ..orderBy([(b) => OrderingTerm.asc(b.addedAt)]))
          .get();
      result[hash] = bookList;
    }
    return result;
  }

  /// 新记录按持久化的会话 UUID 分组；旧记录按批次首本书的时间分组。
  Future<List<ImportBatch>> getImportBatches() async {
    final allBooks = await (select(books)
          ..orderBy([(b) => OrderingTerm.desc(b.addedAt), (b) => OrderingTerm.asc(b.id)]))
        .get();
    final sessions = <String, List<Book>>{};
    final legacy = <List<Book>>[];
    const gap = Duration(minutes: 10);
    for (final book in allBooks) {
      final sessionId = book.importSessionId;
      if (sessionId != null) {
        sessions.putIfAbsent(sessionId, () => []).add(book);
      } else {
        if (legacy.isEmpty || legacy.last.first.addedAt.difference(book.addedAt) > gap) {
          legacy.add([]);
        }
        legacy.last.add(book);
      }
    }
    return [
      for (final entry in sessions.entries)
        ImportBatch._(entry.value.first.addedAt, entry.key, entry.value),
      for (final batch in legacy) ImportBatch._(batch.first.addedAt, null, batch),
    ]..sort((a, b) {
      final order = b.batchTime.compareTo(a.batchTime);
      return order != 0 ? order : a.bookIds.first.compareTo(b.bookIds.first);
    });
  }

  /// 只撤销用户确认过的成员；随后添加到同一会话的书不受影响。
  Future<List<String>> undoImportBatch(ImportBatch batch) => transaction(() async {
        final deleted = <String>[];
        for (final id in batch.bookIds) {
          final book = await getBookById(id);
          if (book != null && book.importSessionId == batch.sessionId &&
              await _deleteBook(id) > 0) {
            deleted.add(id);
          }
        }
        return deleted;
      });

  /// 兼容旧调用方；新调用方应持有 [ImportBatch]，时间可能相同。
  Future<List<({DateTime batchTime, int bookCount, int totalSize})>>
      getImportHistory() async => [
        for (final batch in await getImportBatches())
          (batchTime: batch.batchTime, bookCount: batch.bookCount, totalSize: batch.totalSize),
      ];

  Future<List<Book>> getBooksByImportBatch(DateTime batchTime) async {
    final batches = (await getImportBatches())
        .where((batch) => batch.batchTime.isAtSameMomentAs(batchTime))
        .toList();
    // 不允许时间歧义扩大旧调用方的删除范围。
    if (batches.length != 1) return [];
    return (select(books)..where((b) => b.id.isIn(batches.single.bookIds))).get();
  }

  Future<int> deleteBooksByIds(List<String> bookIds) => transaction(() async {
        var deleted = 0;
        for (final id in bookIds) {
          deleted += await _deleteBook(id);
        }
        return deleted;
      });

  /// 获取存储用量统计：总书籍数、总大小、按格式分组的统计
  Future<({
    int totalBooks,
    int totalSize,
    Map<int, ({int count, int size})> byFormat,
  })> getStorageStats() async {
    final rows = await customSelect(
      'SELECT format AS fmt, COUNT(*) AS cnt, COALESCE(SUM(file_size), 0) AS sz '
      'FROM books GROUP BY format ORDER BY sz DESC',
    ).get();
    final byFormat = <int, ({int count, int size})>{};
    int totalBooks = 0;
    int totalSize = 0;
    for (final r in rows) {
      final fmt = r.read<int>('fmt');
      final cnt = r.read<int>('cnt');
      final sz = r.read<int>('sz');
      byFormat[fmt] = (count: cnt, size: sz);
      totalBooks += cnt;
      totalSize += sz;
    }
    return (totalBooks: totalBooks, totalSize: totalSize, byFormat: byFormat);
  }

  // ==================== Directory Books Queries ====================

  /// 获取目录中的所有书籍（单条 JOIN 查询，消除 N+1）
  Future<List<Book>> getBooksInDirectory(String directoryId) {
    final q = select(books).join([
      innerJoin(directoryBooks, directoryBooks.bookId.equalsExp(books.id)),
    ]);
    q.where(directoryBooks.directoryId.equals(directoryId));
    q.orderBy([OrderingTerm.asc(directoryBooks.sortOrder)]);
    return q.map((row) => row.readTable(books)).get();
  }

  /// 实时流：目录中的书籍
  Stream<List<Book>> watchBooksInDirectory(String directoryId) {
    final q = select(books).join([
      innerJoin(directoryBooks, directoryBooks.bookId.equalsExp(books.id)),
    ]);
    q.where(directoryBooks.directoryId.equals(directoryId));
    q.orderBy([OrderingTerm.asc(directoryBooks.sortOrder)]);
    return q.map((row) => row.readTable(books)).watch();
  }

  /// 添加书籍到目录
  Future<void> addBookToDirectory(String directoryId, String bookId) {
    return into(directoryBooks).insert(
      DirectoryBooksCompanion(
        directoryId: Value(directoryId),
        bookId: Value(bookId),
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  /// 移动所选关系，保留书籍在其他目录的关联。
  Future<void> moveBooksToDirectory(
    Iterable<String> bookIds, {
    String? sourceDirectoryId,
    required String targetDirectoryId,
  }) async {
    if (sourceDirectoryId == targetDirectoryId || bookIds.isEmpty) return;
    await transaction(() async {
      for (final id in bookIds.toSet()) {
        await addBookToDirectory(targetDirectoryId, id);
        if (sourceDirectoryId != null) {
          await removeBookFromDirectory(sourceDirectoryId, id);
        }
      }
    });
  }

  /// 从目录移除书籍
  Future<void> removeBookFromDirectory(String directoryId, String bookId) async {
    await (delete(directoryBooks)
          ..where((db) => db.directoryId.equals(directoryId))
          ..where((db) => db.bookId.equals(bookId))).go();
  }

  /// 获取书籍所在的目录 ID 列表
  Future<List<String>> getDirectoriesForBook(String bookId) async {
    final rows = await (selectOnly(directoryBooks)
          ..addColumns([directoryBooks.directoryId])
          ..where(directoryBooks.bookId.equals(bookId)))
        .get();
    return rows.map((r) => r.read(directoryBooks.directoryId)!).toList();
  }

  // ==================== Tag Queries ====================

  Future<List<Tag>> getAllTags() {
    return (select(tags)..orderBy([(t) => OrderingTerm.asc(t.name)])).get();
  }

  Future<Tag?> getTagByName(String name) {
    return (select(tags)..where((t) => t.name.equals(name))).getSingleOrNull();
  }

  Future<int> insertTag(TagsCompanion tag) {
    return into(tags).insert(tag);
  }

  Future<Tag> insertTagReturning(TagsCompanion tag) =>
      into(tags).insertReturning(tag);

  Future<Tag> getTagById(String id) {
    return (select(tags)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<List<Tag>> getTagsForBook(String bookId) {
    final q = select(tags).join([
      innerJoin(bookTags, bookTags.tagId.equalsExp(tags.id)),
    ]);
    q.where(bookTags.bookId.equals(bookId));
    return q.map((row) => row.readTable(tags)).get();
  }

  Future<List<Book>> getBooksByTag(String tagId) {
    final q = select(books).join([
      innerJoin(bookTags, bookTags.bookId.equalsExp(books.id)),
    ]);
    q.where(bookTags.tagId.equals(tagId));
    return q.map((row) => row.readTable(books)).get();
  }

  Future<void> addTagToBook(String tagId, String bookId) {
    return into(bookTags).insert(
      BookTagsCompanion(tagId: Value(tagId), bookId: Value(bookId)),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<void> removeTagFromBook(String tagId, String bookId) {
    return (delete(bookTags)
          ..where((bt) => bt.tagId.equals(tagId) & bt.bookId.equals(bookId)))
        .go();
  }

  // ==================== Directory Queries ====================

  Future<List<Directory>> getRootDirectories() {
    return (select(directories)..where((d) => d.parentId.isNull())).get();
  }

  Future<List<Directory>> getChildDirectories(String parentId) {
    return (select(directories)..where((d) => d.parentId.equals(parentId))).get();
  }

  /// 批量获取多个目录的直接子目录数与书籍数（消除 N+1 查询）。
  /// 返回 Map: dirId -> (childCount, bookCount)
  Future<Map<String, (int childCount, int bookCount)>> getDirectChildStats(
    List<String> dirIds,
  ) async {
    if (dirIds.isEmpty) return {};
    final placeholders = List.filled(dirIds.length, '?').join(', ');
    final vars = dirIds.map((id) => Variable<String>(id)).toList();

    // 1. 子目录计数
    final childRows = await customSelect(
      'SELECT parent_id AS pid, COUNT(*) AS cnt FROM directories '
      'WHERE parent_id IN ($placeholders) GROUP BY parent_id',
      variables: vars,
    ).get();
    final childMap = <String, int>{
      for (final r in childRows) r.read<String>('pid'): r.read<int>('cnt'),
    };

    // 2. 书籍计数（直接查 directory_books）
    final bookRows = await customSelect(
      'SELECT directory_id AS did, COUNT(*) AS cnt FROM directory_books '
      'WHERE directory_id IN ($placeholders) GROUP BY directory_id',
      variables: vars,
    ).get();
    final bookMap = <String, int>{
      for (final r in bookRows) r.read<String>('did'): r.read<int>('cnt'),
    };

    return {
      for (final id in dirIds) id: (childMap[id] ?? 0, bookMap[id] ?? 0),
    };
  }

  /// 实时流：子目录列表（任何变动自动推送）
  Stream<List<Directory>> watchChildDirectories(String parentId) {
    return (select(directories)..where((d) => d.parentId.equals(parentId))).watch();
  }

  /// 实时流：根目录列表
  Stream<List<Directory>> watchRootDirectories() {
    return (select(directories)..where((d) => d.parentId.isNull())).watch();
  }

  /// 实时流：单个目录
  Stream<Directory?> watchDirectoryById(String id) {
    return (select(directories)..where((d) => d.id.equals(id))).watchSingleOrNull();
  }

  /// 实时流：所有书籍
  Stream<List<Book>> watchAllBooks() {
    return select(books).watch();
  }

  Future<Directory> insertDirectory(DirectoriesCompanion directory) {
    return into(directories).insertReturning(directory);
  }

  Future<Directory> getDirectoryById(String id) {
    return (select(directories)..where((d) => d.id.equals(id))).getSingle();
  }

  Future<void> updateDirectoryName(String id, String newName) async {
    await (update(directories)..where((d) => d.id.equals(id)))
        .write(DirectoriesCompanion(name: Value(newName)));
  }

  /// 在同一事务删除目录树及其关联，不删除书籍。
  Future<void> deleteDirectoryWithContents(String id) => transaction(() async {
        const subtree = '''
          WITH RECURSIVE subtree(id) AS (
            SELECT ? UNION SELECT d.id FROM directories d JOIN subtree s ON d.parent_id = s.id
          )
        ''';
        // 显式通知两张表的订阅者，SQLite 的级联不会通知 Drift。
        await customUpdate(
          '$subtree DELETE FROM directory_books WHERE directory_id IN (SELECT id FROM subtree)',
          variables: [Variable(id)],
          updates: {directoryBooks},
          updateKind: UpdateKind.delete,
        );
        await customUpdate(
          '$subtree DELETE FROM directories WHERE id IN (SELECT id FROM subtree)',
          variables: [Variable(id)],
          updates: {directories},
          updateKind: UpdateKind.delete,
        );
      });

  // ==================== Playlist Queries ====================

  /// 实时流：播放列表及条目数（单条 LEFT JOIN 聚合查询，消除 N+1）
  Stream<List<PlaylistSummary>> watchPlaylists() {
    final query = customSelect(
      'SELECT p.*, COUNT(pi.book_id) AS item_count '
      'FROM playlists p '
      'LEFT JOIN playlist_items pi ON pi.playlist_id = p.id '
      'GROUP BY p.id '
      'ORDER BY p.created_at ASC, p.id ASC',
      readsFrom: {playlists, playlistItems},
    );
    return query.watch().map((rows) => [
          for (final row in rows)
            PlaylistSummary(
              playlist: playlists.map(row.data),
              itemCount: row.read<int>('item_count'),
            ),
        ]);
  }

  Stream<Playlist?> watchPlaylistById(String id) {
    return (select(playlists)..where((p) => p.id.equals(id))).watchSingleOrNull();
  }

  Future<Playlist> insertPlaylist(PlaylistsCompanion playlist) {
    return into(playlists).insertReturning(playlist);
  }

  Future<void> renamePlaylist(String id, String name) {
    return (update(playlists)..where((p) => p.id.equals(id))).write(
      PlaylistsCompanion(name: Value(name), updatedAt: Value(DateTime.now())),
    );
  }

  /// 删除播放列表：显式删除条目以通知 Drift 订阅者，再删列表本身。
  Future<void> deletePlaylist(String id) => transaction(() async {
        await (delete(playlistItems)..where((pi) => pi.playlistId.equals(id))).go();
        await (delete(playlists)..where((p) => p.id.equals(id))).go();
      });

  /// 实时流：播放列表条目（按 sortOrder 排序）
  Stream<List<Book>> watchPlaylistItems(String playlistId) {
    final q = select(books).join([
      innerJoin(playlistItems, playlistItems.bookId.equalsExp(books.id)),
    ]);
    q.where(playlistItems.playlistId.equals(playlistId));
    q.orderBy([
      OrderingTerm.asc(playlistItems.sortOrder),
      OrderingTerm.asc(playlistItems.addedAt),
    ]);
    return q.map((row) => row.readTable(books)).watch();
  }

  /// 读取完整播放队列（阅读页连续播放使用）
  Future<List<Book>> getPlaylistBooks(String playlistId) {
    final q = select(books).join([
      innerJoin(playlistItems, playlistItems.bookId.equalsExp(books.id)),
    ]);
    q.where(playlistItems.playlistId.equals(playlistId));
    q.orderBy([
      OrderingTerm.asc(playlistItems.sortOrder),
      OrderingTerm.asc(playlistItems.addedAt),
    ]);
    return q.map((row) => row.readTable(books)).get();
  }

  /// 添加书籍到播放列表（自动追加到队尾，重复添加忽略）
  Future<void> addBookToPlaylist(String playlistId, String bookId) => transaction(() async {
        final maxExp = playlistItems.sortOrder.max();
        final row = await (selectOnly(playlistItems)
              ..addColumns([maxExp])
              ..where(playlistItems.playlistId.equals(playlistId)))
            .getSingle();
        final nextOrder = (row.read(maxExp) ?? -1) + 1;
        await into(playlistItems).insert(
          PlaylistItemsCompanion(
            playlistId: Value(playlistId),
            bookId: Value(bookId),
            sortOrder: Value(nextOrder),
          ),
          mode: InsertMode.insertOrIgnore,
        );
      });

  Future<void> removeBookFromPlaylist(String playlistId, String bookId) {
    return (delete(playlistItems)
          ..where((pi) => pi.playlistId.equals(playlistId))
          ..where((pi) => pi.bookId.equals(bookId)))
        .go();
  }

  /// 按给定顺序重写条目 sortOrder（同一事务，避免流多次刷新）
  Future<void> reorderPlaylistItems(
    String playlistId,
    List<String> orderedBookIds,
  ) =>
      transaction(() async {
        for (var i = 0; i < orderedBookIds.length; i++) {
          await (update(playlistItems)
                ..where((pi) => pi.playlistId.equals(playlistId))
                ..where((pi) => pi.bookId.equals(orderedBookIds[i])))
              .write(PlaylistItemsCompanion(sortOrder: Value(i)));
        }
      });

  /// 仅更新音频播放位置，不修改 modifiedAt（避免无关刷新）
  Future<void> updateAudioPosition(String bookId, int positionMs) {
    return (update(books)..where((b) => b.id.equals(bookId))).write(
      BooksCompanion(audioPositionMs: Value(positionMs)),
    );
  }

  // ==================== Bookmark / Highlight Queries ====================

  Future<List<Bookmark>> getBookmarksForBook(String bookId) {
    return (select(bookmarks)
          ..where((b) => b.bookId.equals(bookId))
          ..orderBy([(b) => OrderingTerm.asc(b.position)]))
        .get();
  }

  Future<int> insertBookmark(BookmarksCompanion bookmark) {
    return into(bookmarks).insert(bookmark);
  }

  Future<Bookmark> getBookmarkById(String id) {
    return (select(bookmarks)..where((b) => b.id.equals(id))).getSingle();
  }

  Future<void> deleteBookmark(String id) {
    return (delete(bookmarks)..where((b) => b.id.equals(id))).go();
  }

  /// 便捷方法：创建书签
  Future<Bookmark> createBookmark({
    required String bookId,
    String? chapterTitle,
    int? pageNumber,
    double position = 0.0,
    String? note,
  }) {
    return into(bookmarks).insertReturning(BookmarksCompanion(
      bookId: Value(bookId),
      chapterTitle: Value.absentIfNull(chapterTitle),
      pageNumber: Value.absentIfNull(pageNumber),
      position: Value(position),
      note: Value.absentIfNull(note),
    ));
  }

  /// 更新书签笔记/章节标题
  Future<void> updateBookmark(String id, {String? note, String? chapterTitle}) {
    return (update(bookmarks)..where((b) => b.id.equals(id))).write(
      BookmarksCompanion(
        note: note != null ? Value(note) : const Value.absent(),
        chapterTitle: chapterTitle != null ? Value(chapterTitle) : const Value.absent(),
      ),
    );
  }

  Future<List<Highlight>> getHighlightsForBook(String bookId) {
    return (select(highlights)
          ..where((h) => h.bookId.equals(bookId))
          ..orderBy([(h) => OrderingTerm.asc(h.startPosition)]))
        .get();
  }

  Future<int> insertHighlight(HighlightsCompanion highlight) {
    return into(highlights).insert(highlight);
  }

  Future<Highlight> getHighlightById(String id) {
    return (select(highlights)..where((h) => h.id.equals(id))).getSingle();
  }

  Future<void> deleteHighlight(String id) {
    return (delete(highlights)..where((h) => h.id.equals(id))).go();
  }

  /// 便捷方法：创建高亮
  Future<Highlight> createHighlight({
    required String bookId,
    String? chapterTitle,
    int? pageNumber,
    required String textContent,
    double startPosition = 0.0,
    double endPosition = 0.0,
    String? note,
    String color = '#FFEB3B',
  }) {
    return into(highlights).insertReturning(HighlightsCompanion(
      bookId: Value(bookId),
      chapterTitle: Value.absentIfNull(chapterTitle),
      pageNumber: Value.absentIfNull(pageNumber),
      textContent: Value(textContent),
      startPosition: Value(startPosition),
      endPosition: Value(endPosition),
      note: Value.absentIfNull(note),
      color: Value(color),
    ));
  }

  /// 更新高亮笔记/颜色/文本
  Future<void> updateHighlight(String id, {String? note, String? color, String? textContent}) {
    return (update(highlights)..where((h) => h.id.equals(id))).write(
      HighlightsCompanion(
        note: note != null ? Value(note) : const Value.absent(),
        color: color != null ? Value(color) : const Value.absent(),
        textContent: textContent != null ? Value(textContent) : const Value.absent(),
      ),
    );
  }

  // ==================== Reading Session Queries ====================

  /// 插入一条阅读会话,返回会话 id
  Future<String> insertReadingSession({
    required String bookId,
    DateTime? startedAt,
    int? startPage,
  }) async {
    final id = uuid.v4();
    await into(readingSessions).insert(ReadingSessionsCompanion(
      id: Value(id),
      bookId: Value(bookId),
      startedAt: Value(startedAt ?? DateTime.now()),
      startPage: Value.absentIfNull(startPage),
    ));
    return id;
  }

  /// 结束阅读会话,记录时长和页数
  Future<void> endReadingSession(String sessionId, {int? pagesRead, int? endPage}) {
    final now = DateTime.now();
    return (update(readingSessions)..where((s) => s.id.equals(sessionId))).write(
      ReadingSessionsCompanion(
        endedAt: Value(now),
        pagesRead: Value.absentIfNull(pagesRead),
        endPage: Value.absentIfNull(endPage),
      ),
    );
  }

  /// 按结束时间计算会话时长并更新 durationSeconds
  Future<void> finalizeReadingSession(String sessionId) async {
    final session = await (select(readingSessions)..where((s) => s.id.equals(sessionId))).getSingleOrNull();
    if (session == null || session.endedAt == null) return;
    final duration = session.endedAt!.difference(session.startedAt).inSeconds;
    await (update(readingSessions)..where((s) => s.id.equals(sessionId))).write(
      ReadingSessionsCompanion(durationSeconds: Value(duration)),
    );
  }

  /// 获取指定书籍的所有阅读会话
  Future<List<ReadingSession>> getSessionsForBook(String bookId) {
    return (select(readingSessions)
          ..where((s) => s.bookId.equals(bookId))
          ..orderBy([(s) => OrderingTerm.desc(s.startedAt)]))
        .get();
  }

  /// 获取 [start, end) 内开始的会话，午夜只计入当天。
  Future<List<ReadingSession>> getSessionsForDateRange(DateTime start, DateTime end) {
    return (select(readingSessions)
          ..where((s) => s.startedAt.isBiggerOrEqualValue(start) &
              s.startedAt.isSmallerThanValue(end))
          ..orderBy([(s) => OrderingTerm.asc(s.startedAt)]))
        .get();
  }

  Stream<void> watchReadingStatsChanges({bool includeBooks = true}) => customSelect(
        includeBooks ? 'SELECT 1 /* books + sessions */' : 'SELECT 1 /* sessions */',
        readsFrom: {if (includeBooks) books, readingSessions},
      ).watchSingle().map<void>((_) {});

  /// 获取某日的总阅读时长(秒)和总页数
  Future<({int totalSeconds, int totalPages})> getDailyReadingStats(DateTime date) async {
    final dayStart = DateTime(date.year, date.month, date.day);
    final dayEnd = DateTime(date.year, date.month, date.day + 1);
    final sessions = await getSessionsForDateRange(dayStart, dayEnd);
    var totalSeconds = 0;
    var totalPages = 0;
    for (final s in sessions) {
      totalSeconds += s.durationSeconds;
      totalPages += s.pagesRead;
    }
    return (totalSeconds: totalSeconds, totalPages: totalPages);
  }

  /// 获取一周每日统计(周一到周日),返回 7 个元素的列表
  Future<List<({DateTime date, int totalSeconds, int totalPages})>> getWeeklyReadingStats(DateTime weekStart) async {
    final result = <({DateTime date, int totalSeconds, int totalPages})>[];
    for (int i = 0; i < 7; i++) {
      final day = DateTime(weekStart.year, weekStart.month, weekStart.day + i);
      final stats = await getDailyReadingStats(day);
      result.add((date: day, totalSeconds: stats.totalSeconds, totalPages: stats.totalPages));
    }
    return result;
  }

  /// 计算连续阅读天数(streak):从今天往回数连续有阅读记录的天数
  Future<int> getReadingStreak() async {
    var streak = 0;
    final day = DateTime.now();
    for (int i = 0; i < 365; i++) {
      final checkDay = DateTime(day.year, day.month, day.day - i);
      final stats = await getDailyReadingStats(checkDay);
      if (stats.totalSeconds > 0) {
        streak++;
      } else {
        // 今天还没阅读不算中断,从昨天开始算
        if (i > 0) break;
      }
    }
    return streak;
  }

  /// 获取总阅读时长(秒)
  Future<int> getTotalReadingTime() async {
    final sumExp = readingSessions.durationSeconds.sum();
    final query = selectOnly(readingSessions)..addColumns([sumExp]);
    final row = await query.getSingle();
    return row.read<int>(sumExp) ?? 0;
  }

  // ==================== Scan / Import ====================

  Future<ScanHistoryData> startScanRecord(String scanType, {String? scanPath}) {
    return into(scanHistory).insertReturning(
      ScanHistoryCompanion(
        scanType: Value(scanType),
        scanPath: Value.absentIfNull(scanPath),
        startedAt: Value(DateTime.now()),
        status: const Value('running'),
      ),
    );
  }

  Future<void> completeScanRecord(String id, int found, int imported, int skipped, int failed) {
    return (update(scanHistory)..where((s) => s.id.equals(id))).write(
      ScanHistoryCompanion(
        filesFound: Value(found),
        filesImported: Value(imported),
        filesSkipped: Value(skipped),
        filesFailed: Value(failed),
        completedAt: Value(DateTime.now()),
        status: const Value('completed'),
      ),
    );
  }

  // ==================== Watched Directories ====================

  Future<List<WatchedDirectory>> getActiveWatchedDirectories() {
    return (select(watchedDirectories)..where((w) => w.isActive.equals(true))).get();
  }

  Stream<List<WatchedDirectory>> watchActiveDirectories() {
    return (select(watchedDirectories)..where((w) => w.isActive.equals(true))).watch();
  }

  Future<void> addWatchedDirectory(String path, {bool includeSubdirectories = true, int maxDepth = 5}) {
    return into(watchedDirectories).insert(
      WatchedDirectoriesCompanion(
        path: Value(path),
        includeSubdirectories: Value(includeSubdirectories),
        maxDepth: Value(maxDepth),
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<void> removeWatchedDirectory(String id) {
    return (delete(watchedDirectories)..where((w) => w.id.equals(id))).go();
  }

  Future<void> removeWatchedDirectoryByPath(String path) {
    return (delete(watchedDirectories)..where((w) => w.path.equals(path))).go();
  }

  // ==================== Statistics ====================

  Future<int> totalBookCount() async {
    final countExp = books.id.count();
    final query = selectOnly(books)..addColumns([countExp]);
    final row = await query.getSingle();
    return row.read<int>(countExp) ?? 0;
  }

  Future<int> booksReadCount() async {
    final countExp = books.id.count();
    final query = selectOnly(books)
      ..addColumns([countExp])
      ..where(books.readingProgress.equals(1.0));
    final row = await query.getSingle();
    return row.read<int>(countExp) ?? 0;
  }
}