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

@DriftDatabase(
  tables: [
    Books,
    Directories,
    Bookshelves,
    BookshelfBooks,
    Tags,
    BookTags,
    Bookmarks,
    Highlights,
    ScanHistory,
    ImportSessions,
    SearchCache,
    WatchedDirectories,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase._(QueryExecutor executor) : super(executor);

  /// 测试/注入用公开构造函数：直接传入 [QueryExecutor]，
  /// 绕过单例路径。测试可用 `NativeDatabase.memory()` 注入内存数据库。
  ///
  /// 生产代码仍应使用 [getInstance]。
  AppDatabase.forExecutor(QueryExecutor executor) : super(executor);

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
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            await m.addColumn(books, books.txtEncoding);
          }
        },
      );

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

  /// 切换收藏状态
  Future<void> toggleFavorite(String bookId) async {
    final book = await getBookById(bookId);
    if (book == null) return;
    await (update(books)..where((b) => b.id.equals(bookId))).write(
      BooksCompanion(isFavorite: Value(!book.isFavorite)),
    );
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

  Future<int> deleteBook(String bookId) async {
    await (delete(bookmarks)..where((b) => b.bookId.equals(bookId))).go();
    await (delete(highlights)..where((h) => h.bookId.equals(bookId))).go();
    await (delete(bookTags)..where((bt) => bt.bookId.equals(bookId))).go();
    await (delete(bookshelfBooks)..where((bb) => bb.bookId.equals(bookId))).go();
    return (delete(books)..where((b) => b.id.equals(bookId))).go();
  }

  // ==================== Bookshelf Queries ====================

  Future<List<Bookshelve>> getAllBookshelves() {
    return (select(bookshelves)..orderBy([(b) => OrderingTerm.asc(b.sortOrder)])).get();
  }

  Future<List<Bookshelve>> getBookshelvesByDirectory(String directoryId) {
    return (select(bookshelves)
          ..where((b) => b.directoryId.equals(directoryId))
          ..orderBy([(b) => OrderingTerm.asc(b.sortOrder)]))
        .get();
  }

  Future<Bookshelve> insertBookshelf(BookshelvesCompanion bookshelf) {
    return into(bookshelves).insertReturning(bookshelf);
  }

  Future<Bookshelve> getBookshelfById(String id) {
    return (select(bookshelves)..where((b) => b.id.equals(id))).getSingle();
  }

  Future<List<Book>> getBooksInBookshelf(String bookshelfId) {
    final q = select(books).join([
      innerJoin(bookshelfBooks, bookshelfBooks.bookId.equalsExp(books.id)),
    ]);
    q.where(bookshelfBooks.bookshelfId.equals(bookshelfId));
    q.orderBy([OrderingTerm.asc(bookshelfBooks.sortOrder)]);
    return q.map((row) => row.readTable(books)).get();
  }

  Future<void> addBookToBookshelf(String bookshelfId, String bookId) {
    return into(bookshelfBooks).insert(
      BookshelfBooksCompanion(
        bookshelfId: Value(bookshelfId),
        bookId: Value(bookId),
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<void> removeBookFromBookshelf(String bookshelfId, String bookId) async {
    await (delete(bookshelfBooks)
          ..where((bb) => bb.bookshelfId.equals(bookshelfId))
          ..where((bb) => bb.bookId.equals(bookId))).go();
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

  /// 实时流：目录下的书架
  Stream<List<Bookshelve>> watchBookshelvesByDirectory(String directoryId) {
    return (select(bookshelves)
          ..where((b) => b.directoryId.equals(directoryId))
          ..orderBy([(b) => OrderingTerm.asc(b.sortOrder)]))
        .watch();
  }

  /// 实时流：所有书籍
  Stream<List<Book>> watchAllBooks() {
    return select(books).watch();
  }

  /// 实时流：书架中的书籍
  Stream<List<Book>> watchBooksInBookshelf(String bookshelfId) {
    final q = select(books).join([
      innerJoin(bookshelfBooks, bookshelfBooks.bookId.equalsExp(books.id)),
    ]);
    q.where(bookshelfBooks.bookshelfId.equals(bookshelfId));
    q.orderBy([OrderingTerm.asc(bookshelfBooks.sortOrder)]);
    return q.map((row) => row.readTable(books)).watch();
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

  /// 递归删除目录及其所有子目录、子目录下的书架
  Future<void> deleteDirectoryWithContents(String id) async {
    // 1. 递归获取所有子目录 ID
    final allSubDirIds = await _collectSubDirectoryIds(id);

    // 2. 删除所有涉事目录下的书架（bookshelf_books 由 ON DELETE CASCADE 自动清理）
    for (final dirId in allSubDirIds) {
      final shelves = await getBookshelvesByDirectory(dirId);
      for (final shelf in shelves) {
        await (delete(bookshelfBooks)
              ..where((b) => b.bookshelfId.equals(shelf.id)))
            .go();
        await (delete(bookshelves)..where((b) => b.id.equals(shelf.id))).go();
      }
    }

    // 3. 删除目标目录下的书架
    final targetShelves = await getBookshelvesByDirectory(id);
    for (final shelf in targetShelves) {
      await (delete(bookshelfBooks)
            ..where((b) => b.bookshelfId.equals(shelf.id)))
          .go();
      await (delete(bookshelves)..where((b) => b.id.equals(shelf.id))).go();
    }

    // 4. 从最深到最浅删除子目录
    for (final dirId in allSubDirIds.reversed) {
      await (delete(directories)..where((d) => d.id.equals(dirId))).go();
    }

    // 5. 删除目标目录
    await (delete(directories)..where((d) => d.id.equals(id))).go();
  }

  Future<List<String>> _collectSubDirectoryIds(String parentId) async {
    final result = <String>[];
    final children = await getChildDirectories(parentId);
    for (final child in children) {
      result.add(child.id);
      result.addAll(await _collectSubDirectoryIds(child.id));
    }
    return result;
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
  }) async {
    final id = await into(bookmarks).insert(BookmarksCompanion(
      bookId: Value(bookId),
      chapterTitle: Value.absentIfNull(chapterTitle),
      pageNumber: Value.absentIfNull(pageNumber),
      position: Value(position),
      note: Value.absentIfNull(note),
    ));
    return getBookmarkById(id.toString());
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
  }) async {
    final id = await into(highlights).insert(HighlightsCompanion(
      bookId: Value(bookId),
      chapterTitle: Value.absentIfNull(chapterTitle),
      pageNumber: Value.absentIfNull(pageNumber),
      textContent: Value(textContent),
      startPosition: Value(startPosition),
      endPosition: Value(endPosition),
      note: Value.absentIfNull(note),
      color: Value(color),
    ));
    return getHighlightById(id.toString());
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