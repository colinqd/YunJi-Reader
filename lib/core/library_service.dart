import 'dart:async';

import 'package:drift/drift.dart' show Value;

import 'database/database.dart';
import 'scanner/file_scanner.dart';
import 'scanner/scanner_factory.dart';
import 'search/search_engine.dart';
import 'importer/importer.dart';

final class LibraryService {
  final AppDatabase _db;
  final DartFallbackSearchEngine _searchEngine;
  final BookImporter _importer;
  final BaseFileScanner _scanner;

  LibraryService._({
    required AppDatabase db,
    required DartFallbackSearchEngine searchEngine,
    required String coverDir,
    required String cacheDir,
  })  : _db = db,
        _searchEngine = searchEngine,
        _scanner = ScannerFactory.create(db),
        _importer = BookImporter(
          db: db,
          scanner: ScannerFactory.create(db),
          coverDir: coverDir,
          cacheDir: cacheDir,
        );

  static Future<LibraryService>? _instance;

  static Future<LibraryService> getInstance({
    required String coverDir,
    required String cacheDir,
  }) {
    return _instance ??= _openSingleton(coverDir, cacheDir);
  }

  static Future<LibraryService> _openSingleton(
    String coverDir,
    String cacheDir,
  ) async {
    try {
      return await open(
        db: await AppDatabase.getInstance(),
        coverDir: coverDir,
        cacheDir: cacheDir,
      );
    } catch (_) {
      _instance = null;
      rethrow;
    }
  }

  /// 创建使用指定数据库的服务；调用者仍负责关闭数据库。
  static Future<LibraryService> open({
    required AppDatabase db,
    required String coverDir,
    required String cacheDir,
  }) async {
    // 旧的 standalone Tantivy 桥接库未随应用打包。统一由数据库为元数据索引供数。
    final searchEngine = DartFallbackSearchEngine(db);
    await searchEngine.initialize('');
    return LibraryService._(
      db: db,
      searchEngine: searchEngine,
      coverDir: coverDir,
      cacheDir: cacheDir,
    );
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

  Future<Book?> importBook(
    String filePath, {
    String? directoryId,
    List<String>? tags,
    String? fileUri,
    List<FailedFile>? failureSink,
    ImportProgressCallback? onProgress,
    CancelToken? cancelToken,
    String? importBatchId,
  }) {
    return _importer.importSingleFile(
      filePath,
      targetDirectoryId: directoryId,
      tags: tags,
      fileUri: fileUri,
      failureSink: failureSink,
      onProgress: onProgress,
      cancelToken: cancelToken,
      importBatchId: importBatchId,
    );
  }

  Future<BatchImportResult> importDirectory(
    String directoryPath, {
    String? directoryId,
    int concurrency = 4,
    int maxDepth = 5,
    List<String>? allowedExtensions,
    bool recursive = true,
    ImportProgressCallback? onProgress,
    CancelToken? cancelToken,
    String? importBatchId,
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
      targetDirectoryId: directoryId,
      onProgress: onProgress,
      cancelToken: cancelToken,
      importBatchId: importBatchId,
    );
  }

  /// 批量导入文件到指定目录
  Future<BatchImportResult> importBatch(
    List<FileDiscoveryResult> files, {
    String? directoryId,
    int concurrency = 4,
    ImportProgressCallback? onProgress,
    CancelToken? cancelToken,
    String? importBatchId,
  }) {
    return _importer.importBatch(
      files,
      targetDirectoryId: directoryId,
      concurrency: concurrency,
      onProgress: onProgress,
      cancelToken: cancelToken,
      importBatchId: importBatchId,
    );
  }

  Future<BatchImportResult> autoImport({
    String? directoryId,
    ImportProgressCallback? onProgress,
    CancelToken? cancelToken,
    String? importBatchId,
  }) {
    return _importer.importDiscovered(
      targetDirectoryId: directoryId,
      onProgress: onProgress,
      cancelToken: cancelToken,
      importBatchId: importBatchId,
    );
  }

  Future<List<String>> undoImportBatch(ImportBatch batch) =>
      _db.undoImportBatch(batch);

  Stream<ImportProgress> get importProgressStream => _importer.importStream;

  // ============================================================
  // 搜索 API
  // ============================================================

  Future<List<SearchResult>> search(String query, {int limit = 20, int offset = 0}) async {
    return _searchEngine.search(query, limit: limit, offset: offset);
  }

  // ============================================================
  // 目录书籍 API
  // ============================================================

  Future<List<Book>> getBooksInDirectory(String directoryId) {
    return _db.getBooksInDirectory(directoryId);
  }

  Future<void> addBookToDirectory(String directoryId, String bookId) {
    return _db.addBookToDirectory(directoryId, bookId);
  }

  Future<void> removeBookFromDirectory(String directoryId, String bookId) {
    return _db.removeBookFromDirectory(directoryId, bookId);
  }

  Future<List<String>> getDirectoriesForBook(String bookId) {
    return _db.getDirectoriesForBook(bookId);
  }

  // ============================================================
  // 标签 API
  // ============================================================

  Future<List<Tag>> getAllTags() => _db.getAllTags();

  Future<Tag> createTag(String name) async {
    final existing = await _db.getTagByName(name);
    if (existing != null) return existing;

    return _db.insertTagReturning(TagsCompanion.insert(name: name));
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

  Future<void> rebuildSearchIndex() => _searchEngine.rebuildFromDatabase();

  Future<void> dispose() async {
    await _scanner.dispose();
    await _searchEngine.dispose();
    await _importer.dispose();
  }
}