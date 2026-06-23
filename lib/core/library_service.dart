import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import 'database/database.dart';
import 'scanner/file_scanner.dart';
import 'scanner/scanner_factory.dart';
import 'search/search_engine.dart';
import 'importer/importer.dart';

final _logger = Logger('LibraryService');

final class LibraryService {
  final AppDatabase _db;
  final SearchEngine _searchEngine;
  final BookImporter _importer;
  final BaseFileScanner _scanner;

  LibraryService._({
    required AppDatabase db,
    required SearchEngine searchEngine,
    required String coverDir,
    required String cacheDir,
  })  : _db = db,
        _searchEngine = searchEngine,
        _scanner = ScannerFactory.create(db),
        _importer = BookImporter(
          db: db,
          scanner: ScannerFactory.create(db),
          searchEngine: searchEngine,
          coverDir: coverDir,
          cacheDir: cacheDir,
        );

  static LibraryService? _instance;

  static Future<LibraryService> getInstance({
    required String coverDir,
    required String cacheDir,
  }) async {
    if (_instance != null) return _instance!;

    final db = await AppDatabase.getInstance();
    final searchEngine = await _resolveSearchEngine(db, cacheDir);
    await searchEngine.initialize(p.join(cacheDir, 'search_index'));

    _instance = LibraryService._(
      db: db,
      searchEngine: searchEngine,
      coverDir: coverDir,
      cacheDir: cacheDir,
    );
    return _instance!;
  }

  static Future<SearchEngine> _resolveSearchEngine(
    AppDatabase db,
    String cacheDir,
  ) async {
    final tantivyDir = p.join(cacheDir, 'tantivy');
    final tantivy = TantivySearchEngine(db, tantivyDir);
    try {
      await tantivy.initialize(tantivyDir);
      if (tantivy.isInitialized) {
        return tantivy;
      }
    } catch (e) {
      _logger.warning('Tantivy init failed, falling back to Dart: $e');
    }
    final fallback = DartFallbackSearchEngine(db);
    await fallback.initialize(tantivyDir);
    return fallback;
  }

  // ============================================================
  // 扫描 API
  // ============================================================

  Future<List<FileDiscoveryResult>> scanDirectory(String path, {int maxDepth = 5}) {
    return _scanner.scanDirectory(path, maxDepth: maxDepth);
  }

  Future<List<FileDiscoveryResult>> scanCommonDirectories() {
    return _scanner.scanCommonDirectories();
  }

  // ============================================================
  // 导入 API
  // ============================================================

  Future<Book?> importBook(String filePath, {String? bookshelfId, List<String>? tags}) {
    return _importer.importSingleFile(filePath, targetBookshelfId: bookshelfId, tags: tags);
  }

  Future<BatchImportResult> importDirectory(
    String directoryPath, {
    String? bookshelfId,
    int concurrency = 4,
    int maxDepth = 5,
    List<String>? allowedExtensions,
    bool recursive = true,
    ImportProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    final options = DirectoryImportOptions(
      maxDepth: maxDepth,
      allowedExtensions: allowedExtensions,
      concurrency: concurrency,
      recursive: recursive,
    );
    return _importer.importDirectory(
      directoryPath,
      options: options,
      targetBookshelfId: bookshelfId,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
  }

  /// 批量导入文件到指定书架
  Future<BatchImportResult> importBatch(
    List<FileDiscoveryResult> files, {
    String? bookshelfId,
    int concurrency = 4,
    ImportProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) {
    return _importer.importBatch(
      files,
      targetBookshelfId: bookshelfId,
      concurrency: concurrency,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
  }

  Future<BatchImportResult> autoImport({
    String? bookshelfId,
    ImportProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) {
    return _importer.importDiscovered(
        targetBookshelfId: bookshelfId, onProgress: onProgress, cancelToken: cancelToken);
  }

  Stream<ImportProgress> get importProgressStream => _importer.importStream;

  // ============================================================
  // 搜索 API
  // ============================================================

  Future<List<SearchResult>> search(String query, {int limit = 20, int offset = 0}) async {
    return _searchEngine.search(query, limit: limit, offset: offset);
  }

  // ============================================================
  // 书架 API
  // ============================================================

  Future<List<Bookshelve>> getBookshelves({String? directoryId}) {
    if (directoryId != null) {
      return _db.getBookshelvesByDirectory(directoryId);
    }
    return _db.getAllBookshelves();
  }

  Future<Bookshelve> createBookshelf(String name, {String? directoryId}) async {
    final shelf = await _db.insertBookshelf(
      BookshelvesCompanion.insert(
        name: name,
        directoryId: Value.absentIfNull(directoryId),
      ),
    );
    return shelf;
  }

  Future<void> deleteBookshelf(String id) async {
    await (_db.delete(_db.bookshelves)..where((b) => b.id.equals(id))).go();
  }

  Future<void> renameBookshelf(String id, String newName) async {
    await (_db.update(_db.bookshelves)..where((b) => b.id.equals(id)))
        .write(BookshelvesCompanion(name: Value(newName)));
  }

  Future<void> addBookToBookshelf(String bookshelfId, String bookId) async {
    await _db.addBookToBookshelf(bookshelfId, bookId);
  }

  Future<void> removeBookFromBookshelf(String bookshelfId, String bookId) async {
    await (_db.delete(_db.bookshelfBooks)
          ..where((b) => b.bookshelfId.equals(bookshelfId))
          ..where((b) => b.bookId.equals(bookId)))
        .go();
  }

  Future<List<Book>> getBooksInBookshelf(String bookshelfId) async {
    return _db.getBooksInBookshelf(bookshelfId);
  }

  // ============================================================
  // 标签 API
  // ============================================================

  Future<List<Tag>> getAllTags() => _db.getAllTags();

  Future<Tag> createTag(String name) async {
    final existing = await _db.getTagByName(name);
    if (existing != null) return existing;

    final id = await _db.insertTag(TagsCompanion.insert(name: name));
    return _db.getTagById(id.toString());
  }

  Future<void> addTagToBook(String tagId, String bookId) {
    return _db.addTagToBook(tagId, bookId);
  }

  Future<void> removeTagFromBook(String tagId, String bookId) {
    return _db.removeTagFromBook(tagId, bookId);
  }

  // ============================================================
  // 目录 API
  // ============================================================

  Future<List<Directory>> getRootDirectories() => _db.getRootDirectories();
  Future<List<Directory>> getChildDirectories(String parentId) => _db.getChildDirectories(parentId);

  Future<Directory> createDirectory(String name, {String? parentId}) async {
    final dir = await _db.insertDirectory(
      DirectoriesCompanion.insert(
        name: name,
        parentId: Value.absentIfNull(parentId),
      ),
    );
    return dir;
  }

  Future<void> renameDirectory(String id, String newName) async {
    await _db.updateDirectoryName(id, newName);
  }

  Future<void> deleteDirectory(String id) async {
    await _db.deleteDirectoryWithContents(id);
  }

  Future<List<Directory>> getAllDirectories() async {
    final roots = await _db.getRootDirectories();
    final all = <Directory>[...roots];
    for (final root in roots) {
      await _collectSubDirs(all, root.id);
    }
    return all;
  }

  Future<void> _collectSubDirs(List<Directory> collected, String parentId) async {
    final children = await _db.getChildDirectories(parentId);
    for (final child in children) {
      collected.add(child);
      await _collectSubDirs(collected, child.id);
    }
  }

  Future<void> renameBook(String bookId, String newTitle) async {
    await _db.updateBookMetadata(bookId, title: newTitle);
  }

  /// 重新整理所有已存在书籍的书名（迁移旧数据）
  /// 优先使用文件内的主+副书名（EPUB/PDF 元数据），文件名为后备。
  Future<RebuildTitleResult> rebuildAllBookTitles({
    void Function(int processed, int total)? onProgress,
    CancelToken? cancelToken,
  }) {
    return _importer.rebuildAllBookTitles(
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
  }

  // ============================================================
  // 书签 & 标注 API
  // ============================================================

  Future<List<Bookmark>> getBookmarks(String bookId) => _db.getBookmarksForBook(bookId);
  Future<List<Highlight>> getHighlights(String bookId) => _db.getHighlightsForBook(bookId);

  Future<Bookmark> addBookmark(String bookId, double position, {String? chapterTitle, int? pageNumber, String? note}) async {
    final id = await _db.insertBookmark(
      BookmarksCompanion.insert(
        bookId: bookId,
        position: position,
        chapterTitle: Value.absentIfNull(chapterTitle),
        pageNumber: Value.absentIfNull(pageNumber),
        note: Value.absentIfNull(note),
      ),
    );
    return _db.getBookmarkById(id.toString());
  }

  Future<Highlight> addHighlight(String bookId, double startPosition, double endPosition, String text, {String? chapterTitle, int? pageNumber, String? note, String? color}) async {
    final id = await _db.insertHighlight(
      HighlightsCompanion.insert(
        bookId: bookId,
        startPosition: startPosition,
        endPosition: endPosition,
        textContent: text,
        chapterTitle: Value.absentIfNull(chapterTitle),
        pageNumber: Value.absentIfNull(pageNumber),
        note: Value.absentIfNull(note),
        color: Value.absentIfNull(color),
      ),
    );
    return _db.getHighlightById(id.toString());
  }

  // ============================================================
  // 阅读进度 API
  // ============================================================

  Future<void> updateReadingProgress(String bookId, int currentPage, double progress) {
    return _db.updateBookProgress(bookId, currentPage, progress);
  }

  // ============================================================
  // 路径管理
  // ============================================================

  Future<List<WatchedDirectory>> getWatchedDirectories() {
    return _db.getActiveWatchedDirectories();
  }

  Future<void> addWatchedDirectory(String path) {
    return _db.addWatchedDirectory(path);
  }

  // ============================================================
  // 统计
  // ============================================================

  Future<int> getTotalBookCount() => _db.totalBookCount();
  Future<int> getBooksReadCount() => _db.booksReadCount();
  Future<List<Book>> getRecentBooks({int limit = 20}) => _db.getRecentBooks(limit: limit);
  Future<List<Book>> getFavoriteBooks() => _db.getFavoriteBooks();

  Future<void> rebuildSearchIndex() async {
    await _importer.rebuildFullTextIndex();
  }

  Future<void> dispose() async {
    await _scanner.dispose();
    await _searchEngine.dispose();
    await _importer.dispose();
  }
}