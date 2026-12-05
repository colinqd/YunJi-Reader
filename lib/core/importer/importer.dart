import 'dart:async';
import 'dart:io' show File;
import 'dart:typed_data' show Uint8List;

import 'package:drift/drift.dart' show Value;
import 'package:epubx/epubx.dart' show EpubReader, Image;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:logging/logging.dart';

import '../database/database.dart';
import '../database/tables.dart' as tables;
import '../reader/book_file_meta.dart';
import '../reader/comic_reader.dart' as comic_reader;
import '../reader/fb2_reader.dart' as fb2_reader;
import '../reader/kindle_reader.dart' as kindle_reader;
import '../scanner/file_scanner.dart';
import '../search/search_engine.dart';
import '../platform/platform_path.dart';
import 'hash_cache.dart';

// 委托到 PlatformPath 单一来源
const supportedExtensions = PlatformPath.supportedExtensions;

final _logger = Logger('Importer');

enum ImportMode { single, batch, autoDiscover }

final class ImportTask {
  final ImportMode mode;
  final List<FileDiscoveryResult> files;
  final String? sessionId;
  final DateTime startedAt;

  ImportTask({
    required this.mode,
    required this.files,
    this.sessionId,
    DateTime? startedAt,
  }) : startedAt = startedAt ?? DateTime.now();
}

final class ImportProgress {
  final int total;
  final int completed;
  final int succeeded;
  final int failed;
  final int duplicates;
  final String? currentFile;

  const ImportProgress({
    required this.total,
    required this.completed,
    required this.succeeded,
    required this.failed,
    required this.duplicates,
    this.currentFile,
  });

  double get percentage => total > 0 ? completed / total : 0.0;

  ImportProgress copyWith({
    int? completed,
    int? succeeded,
    int? failed,
    int? duplicates,
    String? currentFile,
  }) {
    return ImportProgress(
      total: total,
      completed: completed ?? this.completed,
      succeeded: succeeded ?? this.succeeded,
      failed: failed ?? this.failed,
      duplicates: duplicates ?? this.duplicates,
      currentFile: currentFile ?? this.currentFile,
    );
  }
}

typedef ImportProgressCallback = void Function(ImportProgress progress);

final class BatchImportResult {
  final int total;
  final int succeeded;
  final int failed;
  final int duplicates;
  final List<FailedFile> failedFiles;

  const BatchImportResult({
    required this.total,
    required this.succeeded,
    required this.failed,
    required this.duplicates,
    this.failedFiles = const [],
  });

  BatchImportResult copyWith({
    int? total,
    int? succeeded,
    int? failed,
    int? duplicates,
    List<FailedFile>? failedFiles,
  }) {
    return BatchImportResult(
      total: total ?? this.total,
      succeeded: succeeded ?? this.succeeded,
      failed: failed ?? this.failed,
      duplicates: duplicates ?? this.duplicates,
      failedFiles: failedFiles ?? this.failedFiles,
    );
  }
}

/// 重新整理书名的处理结果
final class RebuildTitleResult {
  final int total;
  final int updated;
  final int failed;
  final int skipped;

  const RebuildTitleResult({
    required this.total,
    required this.updated,
    required this.failed,
    required this.skipped,
  });
}

/// 目录导入的可配置项。所有字段均可选，缺省时保持历史行为。
final class DirectoryImportOptions {
  /// 递归最大深度。根目录为 0 层。
  final int maxDepth;

  /// 是否跟随符号链接。
  final bool followSymlinks;

  /// 仅导入这些扩展名（小写、无点）的文件。`null` 表示导入全部受支持格式。
  final List<String>? allowedExtensions;

  /// 批量导入并发度。
  final int concurrency;

  /// 目录递归开关。`false` 时仅导入顶层目录的文件（maxDepth 强制为 0）。
  final bool recursive;

  const DirectoryImportOptions({
    this.maxDepth = 5,
    this.followSymlinks = false,
    this.allowedExtensions,
    this.concurrency = 4,
    this.recursive = true,
  });
}

/// 单个导入失败文件的明细，用于向用户给出明确提示。
final class FailedFile {
  final String filePath;
  final String reason;

  const FailedFile({required this.filePath, required this.reason});

  @override
  String toString() => 'FailedFile($filePath: $reason)';
}

/// 取消令牌，用于中断批量导入
final class CancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

final class BookImporter {
  final AppDatabase _db;
  final BaseFileScanner _scanner;
  final SearchEngine? _searchEngine;
  final String _coverDir;
  // 保留供未来缓存功能使用
  // ignore: unused_field
  final String _cacheDir;
  final HashCache _hashCache;

  final StreamController<ImportProgress> _importController =
      StreamController<ImportProgress>.broadcast();

  Stream<ImportProgress> get importStream => _importController.stream;

  /// 确保哈希缓存已从磁盘加载（幂等，多次调用安全）。
  bool _cacheLoaded = false;
  Future<void> ensureCacheLoaded() async {
    if (_cacheLoaded) return;
    await _hashCache.load();
    _cacheLoaded = true;
  }

  BookImporter({
    required AppDatabase db,
    required BaseFileScanner scanner,
    SearchEngine? searchEngine,
    required String coverDir,
    required String cacheDir,
    HashCache? hashCache,
  })  : _db = db,
        _scanner = scanner,
        _searchEngine = searchEngine,
        _coverDir = coverDir,
        _cacheDir = cacheDir,
        _hashCache = hashCache ?? HashCache(cacheDir: cacheDir);

  // ============================================================
  // 单文件导入
  // ============================================================

  Future<Book?> importSingleFile(
    String filePath, {
    String? targetDirectoryId,
    List<String>? tags,
    ImportProgressCallback? onProgress,
    String? cachedHash,
    List<FailedFile>? failureSink,
    String? fileUri,
    String? importBatchId,
    CancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) return null;
    final ext = PlatformPath.extension(filePath).toLowerCase();
    if (!_isSupported(ext)) {
      _logger.warning('Unsupported format: $ext ($filePath)');
      failureSink?.add(FailedFile(filePath: filePath, reason: '不支持的格式: $ext'));
      return null;
    }

    onProgress?.call(ImportProgress(
      total: 1,
      completed: 0,
      succeeded: 0,
      failed: 0,
      duplicates: 0,
      currentFile: p.basename(filePath),
    ));

    try {
      // 1. SHA256 哈希计算 + 数据库去重（优先使用缓存哈希）
      // 优先级：传入的 cachedHash > HashCache > 重新计算
      final stat0 = await File(filePath).stat();
      String? hash = cachedHash;
      if (hash == null) {
        final key = HashCache.makeKey(filePath, stat0.size, stat0.modified.millisecondsSinceEpoch);
        hash = _hashCache.get(key);
        if (hash != null) {
          _logger.fine('Hash cache hit: $filePath');
        }
      }
      if (hash == null) {
        hash = await _scanner.computeFileHash(filePath);
        if (hash != null) {
          // 写回缓存（用 stat0 的键），后续导入/扫描可命中
          final key = HashCache.makeKey(filePath, stat0.size, stat0.modified.millisecondsSinceEpoch);
          _hashCache.put(key, hash);
        }
      }
      if (hash == null) {
        _logger.severe('Failed to compute hash: $filePath');
        failureSink?.add(FailedFile(filePath: filePath, reason: '哈希计算失败（文件可能被占用或损坏）'));
        onProgress?.call(const ImportProgress(
          total: 1, completed: 1, succeeded: 0, failed: 1, duplicates: 0,
        ));
        return null;
      }

      if (cancelToken?.isCancelled ?? false) return null;
      final fileHash = hash;
      final existing = await _db.getBookByHash(fileHash);
      if (existing != null) {
        final refreshed = await _db.transaction(() async {
          final current = await _db.getBookByHash(fileHash);
          if (current != null) {
            await _refreshDuplicate(current, filePath, fileUri, targetDirectoryId);
          }
          return current;
        });
        if (refreshed != null) {
          onProgress?.call(const ImportProgress(
            total: 1, completed: 1, succeeded: 0, failed: 0, duplicates: 1,
          ));
          return refreshed;
        }
      }

      // 2. 文件信息
      final file = File(filePath);
      final stat = await file.stat();
      final fileSize = stat.size;
      final format = _extToFormat(ext);

      // 3. 元数据解析 + 封面提取（EPUB只读一次文件，避免内存翻倍）
      String? coverPath;
      _BookMetadata metadata;
      if (ext == 'epub') {
        final result = await _processEpub(filePath, hash);
        metadata = result.metadata;
        coverPath = result.coverPath;
      } else if (ext == 'fb2') {
        final result = await _processFb2(filePath, hash);
        metadata = result.metadata;
        coverPath = result.coverPath;
      } else if (ext == 'cbr' || ext == 'cbz' || ext == 'cb7' || ext == 'cbt') {
        final result = await _processComic(filePath, hash);
        metadata = result.metadata;
        coverPath = result.coverPath;
      } else if (ext == 'mobi' || ext == 'azw3' || ext == 'azw') {
        final result = await _processKindle(filePath, hash);
        metadata = result.metadata;
        coverPath = result.coverPath;
      } else {
        metadata = await _parseMetadata(filePath, ext);
        coverPath = await _extractCover(filePath, ext, hash);
      }

      // 仅数据库写入持有事务，文件读取和封面处理不阻塞其他导入。
      final saved = await _db.transaction(() async {
        if (cancelToken?.isCancelled ?? false) return null;
        // 防止另一个并发批次在解析期间已经插入了同一本书。
        final existing = await _db.getBookByHash(fileHash);
        if (existing != null) {
          await _refreshDuplicate(existing, filePath, fileUri, targetDirectoryId);
          return (book: existing, duplicate: true);
        }
        final bookId = tables.uuid.v4();
        await _db.insertBook(BooksCompanion.insert(
          id: Value(bookId),
          title: metadata.title,
          author: Value.absentIfNull(metadata.author),
          description: Value.absentIfNull(metadata.description),
          publisher: Value.absentIfNull(metadata.publisher),
          isbn: Value.absentIfNull(metadata.isbn),
          language: Value(metadata.language ?? 'zh'),
          format: format,
          filePath: filePath,
          fileSize: fileSize,
          fileHash: fileHash,
          coverPath: Value.absentIfNull(coverPath),
          pageCount: Value.absentIfNull(metadata.pageCount),
          fileUri: Value.absentIfNull(fileUri),
          importSessionId: Value(importBatchId ?? tables.uuid.v4()),
        ));
        if (targetDirectoryId != null) {
          await _db.addBookToDirectory(targetDirectoryId, bookId);
        }
        for (final name in tags ?? const <String>[]) {
          final tag = await _db.getTagByName(name);
          if (tag != null) await _db.addTagToBook(tag.id, bookId);
        }
        final book = await _db.getBookById(bookId);
        if (book == null) throw StateError('Inserted book could not be loaded');
        return (book: book, duplicate: false);
      });
      if (saved == null) return null;
      final book = saved.book;
      if (saved.duplicate) {
        onProgress?.call(const ImportProgress(
          total: 1, completed: 1, succeeded: 0, failed: 0, duplicates: 1,
        ));
        return book;
      }

      // 9. 更新搜索索引
      try {
        await _searchEngine?.addDocument(
          docId: book.id,
          title: book.title,
          author: book.author ?? '',
          body: book.description ?? '',
        );
      } catch (e) {
        _logger.warning('Search index update failed: $e');
      }

      onProgress?.call(const ImportProgress(
        total: 1, completed: 1, succeeded: 1, failed: 0, duplicates: 0,
      ));

      _logger.info('Imported: ${book.title} (${book.id})');
      _importController.add(const ImportProgress(
        total: 1, completed: 1, succeeded: 1, failed: 0, duplicates: 0,
      ));

      return book;
    } catch (e, stack) {
      _logger.severe('Failed to import $filePath', e, stack);
      failureSink?.add(FailedFile(filePath: filePath, reason: '导入异常: $e'));
      onProgress?.call(const ImportProgress(
        total: 1, completed: 1, succeeded: 0, failed: 1, duplicates: 0,
      ));
      return null;
    }
  }

  // ============================================================
  // 批量导入
  // ============================================================

  Future<BatchImportResult> importBatch(
    List<FileDiscoveryResult> files, {
    String? targetDirectoryId,
    int concurrency = 4,
    ImportProgressCallback? onProgress,
    CancelToken? cancelToken,
    String? importBatchId,
  }) async {
    final batchId = importBatchId ?? tables.uuid.v4();
    final total = files.length;
    int succeeded = 0;
    int failed = 0;
    int duplicates = 0;
    final failedDetails = <FailedFile>[];

    await ensureCacheLoaded();

    onProgress?.call(ImportProgress(
      total: total,
      completed: 0,
      succeeded: 0,
      failed: 0,
      duplicates: 0,
    ));

    // 预哈希：用缓存哈希或重新计算（HashCache 优先，避免重复计算 SHA256）
    final preparedFiles = <FileDiscoveryResult>[];
    for (int i = 0; i < files.length; i++) {
      if (cancelToken?.isCancelled ?? false) {
        _logger.info('Batch import cancelled during pre-hash phase');
        break;
      }
      final f = files[i];
      if (f.cachedHash == null) {
        // 先查 HashCache（按路径+大小+修改时间）
        try {
          final stat = await File(f.filePath).stat();
          final key = HashCache.makeKey(
            f.filePath, stat.size, stat.modified.millisecondsSinceEpoch,
          );
          final cached = _hashCache.get(key);
          if (cached != null) {
            f.cachedHash = cached;
            preparedFiles.add(f);
            await Future.delayed(Duration.zero);
            continue;
          }
        } catch (_) {
          // stat 失败则继续走完整哈希路径
        }

        final hash = await _scanner.computeFileHash(f.filePath);
        if (hash != null) {
          f.cachedHash = hash;
          // 写回缓存
          try {
            final stat = await File(f.filePath).stat();
            final key = HashCache.makeKey(
              f.filePath, stat.size, stat.modified.millisecondsSinceEpoch,
            );
            _hashCache.put(key, hash);
          } catch (_) {}
          preparedFiles.add(f);
        } else {
          failed++;
          failedDetails.add(FailedFile(
            filePath: f.filePath,
            reason: '哈希计算失败（文件可能被占用或损坏）',
          ));
        }
      } else {
        preparedFiles.add(f);
      }
      // 每个文件后让出主线程，保持 UI 响应
      await Future.delayed(Duration.zero);
    }

    _logger.info('Batch import: ${preparedFiles.length}/$total files ready');

    // 批内去重：相同 hash 的文件在并发前预淘汰，避免竞争条件。
    final seenHashes = <String>{};
    final dedupedFiles = <FileDiscoveryResult>[];
    for (final f in preparedFiles) {
      if (f.cachedHash != null && seenHashes.contains(f.cachedHash)) {
        duplicates++;
      } else {
        if (f.cachedHash != null) seenHashes.add(f.cachedHash!);
        dedupedFiles.add(f);
      }
    }

    // 分批并发
    for (int i = 0; i < dedupedFiles.length; i += concurrency) {
      if (cancelToken?.isCancelled ?? false) {
        _logger.info('Batch import cancelled at batch $i/${dedupedFiles.length}');
        break;
      }

      final batch = dedupedFiles.skip(i).take(concurrency).toList();

      await Future.wait(batch.map((f) async {
        var duplicate = false;
        final book = await importSingleFile(
          f.filePath,
          targetDirectoryId: targetDirectoryId,
          cachedHash: f.cachedHash,
          failureSink: failedDetails,
          importBatchId: batchId,
          cancelToken: cancelToken,
          onProgress: (progress) => duplicate = progress.duplicates != 0,
        );
        if (duplicate) {
          duplicates++;
        } else if (book != null) {
          succeeded++;
        } else if (!(cancelToken?.isCancelled ?? false)) {
          failed++;
        }
      }));

      final completed = succeeded + failed + duplicates;
      onProgress?.call(ImportProgress(
        total: total,
        completed: completed,
        succeeded: succeeded,
        failed: failed,
        duplicates: duplicates,
      ));

      // 每批之间让出主线程，保持 UI 响应
      await Future.delayed(const Duration(milliseconds: 30));
    }

    _logger.info('Batch import done: $succeeded succeeded, $failed failed, $duplicates duplicates');
    return BatchImportResult(
      total: total,
      succeeded: succeeded,
      failed: failed,
      duplicates: duplicates,
      failedFiles: failedDetails,
    );
  }

  // ============================================================
  // 重新整理书名（迁移旧数据）
  // ============================================================

  /// 重新整理所有已存在书籍的书名：
  /// 优先使用文件内的主+副书名（EPUB/PDF 元数据），文件名为后备。
  /// 适用于旧版本清洗逻辑截断副标题的存量数据。
  ///
  /// 返回处理结果：扫描到 / 已更新 / 失败 / 跳过。
  Future<RebuildTitleResult> rebuildAllBookTitles({
    void Function(int processed, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final books = await _db.getAllBooks();
    final total = books.length;
    int updated = 0;
    int failed = 0;
    int skipped = 0;

    _logger.info('Rebuild titles: $total books to process');

    for (int i = 0; i < books.length; i++) {
      if (cancelToken?.isCancelled ?? false) {
        _logger.info('Rebuild titles cancelled at $i/$total');
        break;
      }

      final book = books[i];
      try {
        final file = File(book.filePath);
        if (!await file.exists()) {
          _logger.warning('Rebuild titles: file missing for ${book.id} (${book.filePath})');
          skipped++;
          continue;
        }

        final ext = PlatformPath.extension(book.filePath).toLowerCase();
        String? newTitle;

        if (ext == 'epub') {
          // EPUB 优先使用 sanitizeEpubTitle(Epub.Title)
          try {
            final bytes = await file.readAsBytes();
            final epub = await EpubReader.openBook(bytes);
            newTitle = sanitizeEpubTitle(epub.Title);
          } catch (e) {
            _logger.warning('Rebuild titles: EPUB parse failed for ${book.filePath}: $e');
          }
        } else if (ext == 'pdf') {
          // PDF 使用 _parsePdfMetadata 提取的 Title
          try {
            final metadata = await _parsePdfMetadata(book.filePath);
            if (metadata.title.isNotEmpty) {
              newTitle = sanitizeEpubTitle(metadata.title);
            }
          } catch (e) {
            _logger.warning('Rebuild titles: PDF parse failed for ${book.filePath}: $e');
          }
        }

        // 后备：使用 _fileNameToTitle
        newTitle ??= _fileNameToTitle(book.filePath);

        // 清理空字符串
        if (newTitle.trim().isEmpty) {
          skipped++;
          continue;
        }

        // 若新旧标题不同，更新数据库
        if (newTitle != book.title) {
          await _db.updateBookMetadata(book.id, title: newTitle);
          // 同步更新搜索索引
          try {
            await _searchEngine?.addDocument(
              docId: book.id,
              title: newTitle,
              author: book.author ?? '',
              body: book.description ?? '',
            );
          } catch (_) {}
          updated++;
          _logger.fine('Rebuild title: "${book.title}" -> "$newTitle"');
        } else {
          skipped++;
        }
      } catch (e, st) {
        _logger.severe('Rebuild titles: failed for ${book.id}', e, st);
        failed++;
      }

      onProgress?.call(i + 1, total);
      // 让出主线程
      await Future.delayed(Duration.zero);
    }

    _logger.info('Rebuild titles done: $updated updated, $failed failed, $skipped skipped (of $total)');
    return RebuildTitleResult(
      total: total,
      updated: updated,
      failed: failed,
      skipped: skipped,
    );
  }

  // ============================================================
  // 目录导入（扫描 + 预筛 + 批量导入 + 失败明细收集）
  // ============================================================

  /// 导入指定目录下的所有受支持文件（递归遍历所有次级目录）。
  ///
  /// - 自动跳过不支持扩展名的文件，并记录到 [BatchImportResult.failedFiles]。
  /// - 借助 [HashCache] 避免对未修改文件重复计算哈希。
  /// - 导入结束后尝试把缓存刷盘（flush 失败不影响导入结果）。
  Future<BatchImportResult> importDirectory(
    String directoryPath, {
    DirectoryImportOptions? options,
    String? targetDirectoryId,
    ImportProgressCallback? onProgress,
    CancelToken? cancelToken,
    String? importBatchId,
  }) async {
    final opts = options ?? const DirectoryImportOptions();
    // 非递归模式：强制 maxDepth = 0，仅导入顶层目录文件。
    final maxDepth = opts.recursive ? opts.maxDepth : 0;

    await ensureCacheLoaded();

    _logger.info('Directory import start: $directoryPath '
        '(maxDepth=$maxDepth, followLinks=${opts.followSymlinks}, '
        'exts=${opts.allowedExtensions?.length ?? "all"})');

    // 1. 递归扫描
    List<FileDiscoveryResult> scanned;
    try {
      scanned = await _scanner.scanDirectory(
        directoryPath,
        maxDepth: maxDepth,
        followSymlinks: opts.followSymlinks,
        allowedExtensions: opts.allowedExtensions,
      );
    } catch (e, st) {
      _logger.severe('Directory scan failed: $directoryPath', e, st);
      return BatchImportResult(
        total: 0,
        succeeded: 0,
        failed: 0,
        duplicates: 0,
        failedFiles: [FailedFile(filePath: directoryPath, reason: '目录扫描失败: $e')],
      );
    }

    if (scanned.isEmpty) {
      _logger.info('Directory import: no supported files under $directoryPath');
      return const BatchImportResult(
        total: 0, succeeded: 0, failed: 0, duplicates: 0,
      );
    }

    // 2. 批量导入（内部已做 HashCache 预筛 + DB 去重）
    BatchImportResult result;
    try {
      result = await importBatch(
        scanned,
        targetDirectoryId: targetDirectoryId,
        concurrency: opts.concurrency,
        onProgress: onProgress,
        cancelToken: cancelToken,
        importBatchId: importBatchId,
      );
    } catch (e, st) {
      _logger.severe('Directory import batch failed', e, st);
      // 刷盘失败可忽略；返回部分结果
      await _safeFlush();
      return BatchImportResult(
        total: scanned.length,
        succeeded: 0,
        failed: scanned.length,
        duplicates: 0,
        failedFiles: [FailedFile(filePath: directoryPath, reason: '批量导入异常: $e')],
      );
    }

    // 3. 刷盘缓存
    await _safeFlush();

    // importBatch 已返回逐文件失败明细（result.failedFiles），无需事后推断
    return result;
  }

  Future<void> _safeFlush() async {
    try {
      await _hashCache.flush();
    } catch (e) {
      _logger.warning('HashCache flush failed: $e');
    }
  }

  // ============================================================
  // 自动发现导入
  // ============================================================

  Future<BatchImportResult> importDiscovered({
    String? targetDirectoryId,
    ImportProgressCallback? onProgress,
    CancelToken? cancelToken,
    String? importBatchId,
  }) async {
    _logger.info('Starting auto-discovery import...');

    final candidates = await _scanner.scanCommonDirectories();
    _logger.info('Auto-discovery found ${candidates.length} candidates');

    if (candidates.isEmpty) {
      return const BatchImportResult(
        total: 0, succeeded: 0, failed: 0, duplicates: 0,
      );
    }

    final newFiles = await _scanner.filterNewFiles(candidates);
    _logger.info('After dedup: ${newFiles.length} new files');

    if (newFiles.isEmpty) {
      return BatchImportResult(
        total: candidates.length,
        succeeded: 0,
        failed: 0,
        duplicates: candidates.length - newFiles.length,
      );
    }

    return importBatch(
      newFiles,
      targetDirectoryId: targetDirectoryId,
      onProgress: onProgress,
      cancelToken: cancelToken,
      importBatchId: importBatchId,
    );
  }

  // ============================================================
  // EPUB 合并处理（只读一次文件，同时提取元数据和封面）
  // ============================================================

  Future<_EpubProcessResult> _processEpub(String filePath, String hash) async {
    _BookMetadata metadata;
    String? coverPath;

    try {
      final bytes = await File(filePath).readAsBytes();
      final epub = await EpubReader.openBook(bytes);

      // 提取元数据
      final title = _sanitizeTitle(epub.Title) ?? _fileNameToTitle(filePath);
      final author = _sanitizeString(epub.Author);
      final meta = epub.Schema?.Package?.Metadata;
      final description = _sanitizeString(meta?.Description);
      final publisher = _sanitizeString(
        meta?.Publishers != null && meta!.Publishers!.isNotEmpty
            ? meta.Publishers!.first
            : null,
      );
      final language = _sanitizeString(
        meta?.Languages != null && meta!.Languages!.isNotEmpty
            ? meta.Languages!.first
            : null,
      );
      metadata = _BookMetadata(
        title: title,
        author: author,
        description: description,
        publisher: publisher,
        isbn: null,
        language: language,
        pageCount: null,
      );

      // 提取封面（复用已读取的 bytes，不再重复读文件）
      try {
        final Image? coverImage = await epub.readCover();
        if (coverImage != null) {
          final jpgBytes = img.encodeJpg(coverImage);
          if (jpgBytes.isNotEmpty) {
            final cp = _coverPath(hash);
            final coverFile = File(cp);
            if (!await coverFile.exists()) {
              await coverFile.writeAsBytes(jpgBytes);
              _logger.fine('Cover extracted: $cp');
            }
            coverPath = cp;
          }
        }
      } catch (e) {
        _logger.warning('EPUB cover extraction failed: $e');
      }
    } catch (e) {
      _logger.warning('EPUB parse failed, falling back to generic: $filePath', e);
      metadata = await _parseGenericMetadata(filePath);
    }

    coverPath ??= await _generateDefaultCover(filePath, hash);
    return _EpubProcessResult(metadata: metadata, coverPath: coverPath);
  }

  /// FB2：解析元数据与内嵌封面。
  Future<_EpubProcessResult> _processFb2(String filePath, String hash) async {
    _BookMetadata metadata;
    String? coverPath;
    try {
      final meta = await fb2_reader.Fb2Reader.inspect(filePath);
      metadata = _metadataFromFileMeta(meta, filePath);
      coverPath = await _writeCoverFromBytes(meta.coverBytes, hash);
    } catch (e) {
      _logger.warning('FB2 parse failed, falling back to generic: $filePath', e);
      metadata = await _parseGenericMetadata(filePath);
    }
    coverPath ??= await _generateDefaultCover(filePath, hash);
    return _EpubProcessResult(metadata: metadata, coverPath: coverPath);
  }

  /// Kindle：读取 EXTH 元数据与封面。
  Future<_EpubProcessResult> _processKindle(String filePath, String hash) async {
    _BookMetadata metadata;
    String? coverPath;
    try {
      final meta = await kindle_reader.KindleReader.inspect(filePath);
      metadata = _metadataFromFileMeta(meta, filePath);
      coverPath = await _writeCoverFromBytes(meta.coverBytes, hash);
    } catch (e) {
      _logger.warning('Kindle inspect failed, falling back to generic: $filePath', e);
      metadata = await _parseGenericMetadata(filePath);
    }
    coverPath ??= await _generateDefaultCover(filePath, hash);
    return _EpubProcessResult(metadata: metadata, coverPath: coverPath);
  }

  /// 漫画：读取页数并用首图生成封面。
  Future<_EpubProcessResult> _processComic(String filePath, String hash) async {
    _BookMetadata metadata;
    String? coverPath;
    try {
      final meta = await comic_reader.ComicReader.inspect(filePath);
      metadata = _metadataFromFileMeta(meta, filePath);
      coverPath = await _writeCoverFromBytes(meta.coverBytes, hash);
    } catch (e) {
      _logger.warning('Comic inspect failed, falling back to generic: $filePath', e);
      metadata = await _parseGenericMetadata(filePath);
    }
    coverPath ??= await _generateDefaultCover(filePath, hash);
    return _EpubProcessResult(metadata: metadata, coverPath: coverPath);
  }

  /// 把解析器给出的元数据转换为内部结构，统一做标题清洗。
  _BookMetadata _metadataFromFileMeta(BookFileMeta meta, String filePath) {
    final fallbackTitle = _fileNameToTitle(filePath);
    return _BookMetadata(
      title: sanitizeEpubTitle(meta.title) ??
          sanitizeEpubTitle(fallbackTitle) ??
          fallbackTitle,
      author: _sanitizeString(meta.author),
      description: _sanitizeString(meta.description),
      publisher: _sanitizeString(meta.publisher),
      isbn: _sanitizeString(meta.isbn),
      language: _sanitizeString(meta.language),
      pageCount: meta.pageCount,
    );
  }

  /// 将原始封面字节解码、缩放后写盘；失败返回 null 交给默认封面。
  Future<String?> _writeCoverFromBytes(Uint8List? bytes, String hash) async {
    if (bytes == null || bytes.isEmpty) return null;
    final coverPath = _coverPath(hash);
    final coverFile = File(coverPath);
    if (await coverFile.exists()) return coverPath;
    try {
      final original = img.decodeImage(bytes);
      if (original == null) return null;
      final thumbnail = img.copyResize(original, width: 300, height: 400);
      final jpgBytes = img.encodeJpg(thumbnail, quality: 80);
      if (jpgBytes.isEmpty) return null;
      await coverFile.writeAsBytes(jpgBytes, flush: true);
      _logger.fine('Cover written: $coverPath');
      return coverPath;
    } catch (e) {
      _logger.warning('Cover write failed: $e');
      return null;
    }
  }

  // ============================================================
  // 元数据解析
  // ============================================================

  Future<_BookMetadata> _parseMetadata(String filePath, String ext) async {
    switch (ext) {
      case 'epub':
        return _parseEpubMetadata(filePath);
      case 'pdf':
        return _parsePdfMetadata(filePath);
      case 'mobi':
        return _parseMobiMetadata(filePath);
      case 'txt':
        return _parseTextMetadata(filePath);
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'bmp':
      case 'webp':
        return _parseImageMetadata(filePath);
      case 'mp3':
      case 'wav':
      case 'ogg':
      case 'flac':
      case 'aac':
      case 'm4a':
        return _parseAudioMetadata(filePath);
      default:
        return _parseGenericMetadata(filePath);
    }
  }

  Future<_BookMetadata> _parseEpubMetadata(String filePath) async {
    try {
      // epubx 4.x: EpubReader.openBook(bytes) 返回 EpubBookRef
      final bytes = await File(filePath).readAsBytes();
      final epub = await EpubReader.openBook(bytes);
      // 优先用文件元数据标题并清洗；元数据无标题时用文件名并清洗
      final rawTitle = epub.Title;
      final title = sanitizeEpubTitle(rawTitle) ?? _fileNameToTitle(filePath);
      final author = _sanitizeString(epub.Author);
      // 描述、出版商、语言在 Schema.Package.Metadata 中
      final metadata = epub.Schema?.Package?.Metadata;
      final description = _sanitizeString(metadata?.Description);
      final publisher = _sanitizeString(
        metadata?.Publishers != null && metadata!.Publishers!.isNotEmpty
            ? metadata.Publishers!.first
            : null,
      );
      final language = _sanitizeString(
        metadata?.Languages != null && metadata!.Languages!.isNotEmpty
            ? metadata.Languages!.first
            : null,
      );

      return _BookMetadata(
        title: title,
        author: author,
        description: description,
        publisher: publisher,
        isbn: null,
        language: language,
        pageCount: null,
      );
    } catch (e) {
      _logger.warning('EPUB parse failed, falling back to generic: $filePath', e);
      return _parseGenericMetadata(filePath);
    }
  }

  Future<_BookMetadata> _parsePdfMetadata(String filePath) async {
    try {
      // 只读取文件头部用于元数据提取，避免大PDF导致OOM
      final file = File(filePath);
      final fileSize = await file.length();
      String? title;
      String? author;

      try {
        final raf = await file.open();
        try {
          final headerBytes = await raf.read(8192);
          // 字节级查找 /Title (...) 与 /Author (...)，避免 Latin-1 解码丢失中文
          title = _extractPdfStringField(headerBytes, 'Title');
          author ??= _extractPdfStringField(headerBytes, 'Author');
        } finally {
          await raf.close();
        }
      } catch (_) {}

      // PDF 平均每页约 100KB，按文件大小估算页数
      final estimatedPages = (fileSize / (100 * 1024)).ceil().clamp(1, 10000);

      return _BookMetadata(
        title: title ?? _fileNameToTitle(filePath),
        author: author,
        description: null,
        publisher: null,
        isbn: null,
        language: null,
        pageCount: estimatedPages,
      );
    } catch (e) {
      _logger.warning('PDF metadata parse failed: $e');
      return _BookMetadata(
        title: _fileNameToTitle(filePath),
        author: null,
        description: null,
        publisher: null,
        isbn: null,
        language: null,
        pageCount: null,
      );
    }
  }

  /// 从 PDF 字节流中查找 `/<field> ( ... )` 或 `/<field><...>` 字符串字段并解码。
  ///
  /// PDF 字符串可以是：
  /// - 括号字面量 `(...)`：以 `\xFE\xFF` 开头为 UTF-16BE，否则 PDFDocEncoding/Latin-1
  /// - 十六进制 `<...>`：同样规则
  ///
  /// 直接用 [String.fromCharCodes] 解码会丢失多字节中文，此处用字节级解析。
  String? _extractPdfStringField(Uint8List bytes, String field) {
    final fieldBytes = Uint8List.fromList('/$field'.codeUnits);
    // 查找 /Field
    for (int i = 0; i < bytes.length - fieldBytes.length; i++) {
      if (_bytesEqual(bytes, i, fieldBytes)) {
        int j = i + fieldBytes.length;
        // 跳过空白
        while (j < bytes.length && _isPdfSpace(bytes[j])) {
          j++;
        }
        if (j >= bytes.length) return null;
        if (bytes[j] == 0x28) {
          // 括号字面量
          return _decodePdfLiteralString(bytes, j);
        } else if (bytes[j] == 0x3C) {
          // 十六进制 <...>
          return _decodePdfHexString(bytes, j);
        }
        return null;
      }
    }
    return null;
  }

  bool _bytesEqual(Uint8List src, int start, Uint8List target) {
    if (start + target.length > src.length) return false;
    for (int i = 0; i < target.length; i++) {
      if (src[start + i] != target[i]) return false;
    }
    return true;
  }

  bool _isPdfSpace(int b) =>
      b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D || b == 0x0C;

  /// 解码 PDF 括号字面量字符串，处理转义与 UTF-16BE。
  String? _decodePdfLiteralString(Uint8List bytes, int openParen) {
    final content = <int>[];
    int i = openParen + 1;
    int depth = 1;
    while (i < bytes.length && depth > 0) {
      final b = bytes[i];
      if (b == 0x5C) {
        // 反斜杠转义
        i++;
        if (i >= bytes.length) break;
        final e = bytes[i];
        switch (e) {
          case 0x6E: content.add(0x0A); break; // \n
          case 0x72: content.add(0x0D); break; // \r
          case 0x74: content.add(0x09); break; // \t
          case 0x62: content.add(0x08); break; // \b
          case 0x66: content.add(0x0C); break; // \f
          case 0x28: content.add(0x28); break; // \(
          case 0x29: content.add(0x29); break; // \)
          case 0x5C: content.add(0x5C); break; // \\
          case 0x0A: case 0x0D: break; // 行继续
          default:
            if (e >= 0x30 && e <= 0x37) {
              // 八进制 \ddd
              int val = e - 0x30;
              int k = 1;
              while (k < 3 && i + 1 < bytes.length) {
                final nb = bytes[i + 1];
                if (nb >= 0x30 && nb <= 0x37) {
                  val = val * 8 + (nb - 0x30);
                  i++;
                  k++;
                } else {
                  break;
                }
              }
              content.add(val & 0xFF);
            } else {
              content.add(e);
            }
        }
      } else if (b == 0x28) {
        depth++;
        content.add(b);
      } else if (b == 0x29) {
        depth--;
        if (depth == 0) break;
        content.add(b);
      } else {
        content.add(b);
      }
      i++;
    }
    return _decodePdfBytes(Uint8List.fromList(content));
  }

  /// 解码 PDF 十六进制字符串 <...>。
  String? _decodePdfHexString(Uint8List bytes, int openAngle) {
    final hex = <int>[];
    int i = openAngle + 1;
    while (i < bytes.length && bytes[i] != 0x3E) {
      final b = bytes[i];
      if (_isHexDigit(b)) hex.add(b);
      i++;
    }
    if (hex.isEmpty) return null;
    // 配对成字节
    final out = <int>[];
    for (int k = 0; k + 1 < hex.length; k += 2) {
      out.add((_hexVal(hex[k]) << 4) | _hexVal(hex[k + 1]));
    }
    if (hex.length % 2 == 1) {
      out.add(_hexVal(hex.last) << 4);
    }
    return _decodePdfBytes(Uint8List.fromList(out));
  }

  bool _isHexDigit(int b) =>
      (b >= 0x30 && b <= 0x39) ||
      (b >= 0x41 && b <= 0x46) ||
      (b >= 0x61 && b <= 0x66);

  int _hexVal(int b) {
    if (b >= 0x30 && b <= 0x39) return b - 0x30;
    if (b >= 0x41 && b <= 0x46) return b - 0x41 + 10;
    return b - 0x61 + 10;
  }

  /// 解码 PDF 字符串字节：检测 UTF-16BE BOM，否则按 Latin-1。
  String _decodePdfBytes(Uint8List content) {
    if (content.length >= 2 &&
        content[0] == 0xFE &&
        content[1] == 0xFF) {
      // UTF-16BE（去 BOM）
      final codes = <int>[];
      for (int i = 2; i + 1 < content.length; i += 2) {
        codes.add((content[i] << 8) | content[i + 1]);
      }
      return String.fromCharCodes(codes);
    }
    // 非 UTF-16：按 Latin-1 解码（PDFDocEncoding 兼容 ASCII）
    var s = String.fromCharCodes(content);
    // 去除常见首尾空白
    s = s.trim();
    if (s.isEmpty) return '';
    // 若含大量替换字符，可能是 GBK，尝试 GBK 解码（保留 Latin-1 作为后备）
    return s;
  }

  Future<_BookMetadata> _parseMobiMetadata(String filePath) async {
    return _BookMetadata(
      title: sanitizeEpubTitle(_fileNameToTitle(filePath)) ?? _fileNameToTitle(filePath),
      author: null,
      description: null,
      publisher: null,
      isbn: null,
      language: null,
      pageCount: null,
    );
  }

  Future<_BookMetadata> _parseTextMetadata(String filePath) async {
    try {
      final file = File(filePath);
      final size = await file.length();
      final pageCount = (size / 2000).ceil();
      return _BookMetadata(
        title: sanitizeEpubTitle(_fileNameToTitle(filePath)) ?? _fileNameToTitle(filePath),
        author: null,
        description: null,
        publisher: null,
        isbn: null,
        language: null,
        pageCount: pageCount,
      );
    } catch (e) {
      _logger.warning('TXT parse failed: $e');
      return _parseGenericMetadata(filePath);
    }
  }

  Future<_BookMetadata> _parseGenericMetadata(String filePath) async {
    return _BookMetadata(
      title: sanitizeEpubTitle(_fileNameToTitle(filePath)) ?? _fileNameToTitle(filePath),
      author: null,
      description: null,
      publisher: null,
      isbn: null,
      language: null,
      pageCount: null,
    );
  }

  Future<_BookMetadata> _parseImageMetadata(String filePath) async {
    try {
      final file = File(filePath);
      String? description;

      try {
        final bytes = await file.readAsBytes();
        final decoded = img.decodeImage(bytes);
        if (decoded != null) {
          description = '${decoded.width} x ${decoded.height}';
        }
      } catch (_) {}

      return _BookMetadata(
        title: sanitizeEpubTitle(_fileNameToTitle(filePath)) ?? _fileNameToTitle(filePath),
        author: null,
        description: description,
        publisher: null,
        isbn: null,
        language: null,
        pageCount: 1,
      );
    } catch (e) {
      _logger.warning('Image metadata parse failed: $e');
      return _parseGenericMetadata(filePath);
    }
  }

  Future<_BookMetadata> _parseAudioMetadata(String filePath) async {
    try {
      final file = File(filePath);
      final size = await file.length();

      return _BookMetadata(
        title: sanitizeEpubTitle(_fileNameToTitle(filePath)) ?? _fileNameToTitle(filePath),
        author: null,
        description: _formatFileSize(size),
        publisher: null,
        isbn: null,
        language: null,
        pageCount: null,
      );
    } catch (e) {
      _logger.warning('Audio metadata parse failed: $e');
      return _parseGenericMetadata(filePath);
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// 严格清理书籍名称：
  /// 仅保留核心书名主标题，彻底清除分类标识、目录层级、章节号、副标题、版本说明、卷册标识等。
  String _fileNameToTitle(String filePath) {
    var name = p.basenameWithoutExtension(filePath);

    // 0. 识别 SAF 缓存路径产生的 "primary_XXX_书名" 格式（防御性修复）
    //    Kotlin cacheSafFile 曾使用 uri.lastPathSegment（document ID 如 "primary:Books/玄幻/三体.epub"），
    //    冒号被替换为下划线后整个路径变成了文件名。取最后一段作为实际书名。
    if (name.startsWith('primary_') || name.startsWith('secondary_') || name.startsWith('tertiary_')) {
      final parts = name.split('_').where((s) => s.isNotEmpty).toList();
      if (parts.length > 1) {
        name = parts.last;
      }
    }

    // 1. 移除文件扩展名前的常见标记（如 .epub / .pdf / .txt 已在 basenameWithoutExtension 去除）
    //    但用户可能在文件名里再写 .epub 字样，再保险一次
    name = name.replaceAll(
      RegExp(r'\.(epub|pdf|txt|mobi|azw3|azw|fb2|rtf|doc|docx|html|htm|chm|umd)$',
          caseSensitive: false),
      '',
    );

    // 2. 移除成对的括号内容（[xxx] (xxx) 【xxx】 《xxx》 〈xxx〉）
    name = name.replaceAll(RegExp(r'\[[^\]]*\]'), ' ');
    name = name.replaceAll(RegExp(r'\([^\)]*\)'), ' ');
    name = name.replaceAll(RegExp(r'【[^】]*】'), ' ');
    name = name.replaceAll(RegExp(r'《[^》]*】|《[^》]*》'), ' ');
    name = name.replaceAll(RegExp(r'〈[^〉]*〉'), ' ');

    // 3. 移除"作者"标签，如"作者：xxx"、"by xxx"、"【完】"
    name = name.replaceAll(RegExp(r'作者\s*[:：]\s*[^\s]+', caseSensitive: false), ' ');
    name = name.replaceAll(RegExp(r'\bby\s+[^\s]+', caseSensitive: false), ' ');
    name = name.replaceAll(RegExp(r'【完结?】|【全】|【精校】|【校对版】',
        caseSensitive: false), ' ');
    name = name.replaceAll(RegExp(r'\[完\]|\[全本\]|\[校对\]',
        caseSensitive: false), ' ');

    // 4. 移除卷册标识：第X卷/第X部/第X册/Vol.X/Volume X/(X)
    name = name.replaceAll(
      RegExp(r'第\s*[0-9零一二三四五六七八九十百千万]+\s*[卷部册集篇回章节]',
          caseSensitive: false),
      ' ',
    );
    name = name.replaceAll(
      RegExp(r'\bvol\.?\s*[0-9零一二三四五六七八九十]+\b', caseSensitive: false),
      ' ',
    );
    name = name.replaceAll(
      RegExp(r'\bvolume\s*[0-9]+\b', caseSensitive: false),
      ' ',
    );

    // 5. 移除章节号前缀：第001章 / 001 / 1. / 1- 等
    name = name.replaceAll(
      RegExp(r'^\s*第\s*[0-9零一二三四五六七八九十百千]+\s*章\s*'),
      '',
    );
    name = name.replaceAll(
      RegExp(r'^\s*[0-9]{1,4}\s*[\.\-\_]\s*'),
      '',
    );

    // 6. 移除版本/格式/类型信息
    name = name.replaceAll(
      RegExp(r'(修订版|增订版|典藏版|纪念版|完整版|未删减版|未删节版|精华版|'
          r'普及版|珍藏版|精装版|平装版|影印版|扫描版|高清版|超清版|'
          r'简体版|繁体版|原版|官方版|正式版|试用版|'
          r'v\s*[0-9]+(?:\.[0-9]+)*|'
          r'ver(?:sion)?\.?\s*[0-9]+(?:\.[0-9]+)*|'
          r'beta|alpha|rc\s*[0-9]*|final)',
          caseSensitive: false),
      ' ',
    );

    // 7. 移除文件类型/格式信息
    name = name.replaceAll(
      RegExp(r'(txt|epub|pdf|mobi|azw3|azw|fb2|umd|chm|doc|html?)\s*版?',
          caseSensitive: false),
      ' ',
    );

    // 8. 移除"分类/标签"类信息：[玄幻] (修真) 等等已在步骤2处理；这里处理
    //    "分类：xxx" / "标签：xxx" / "类型：xxx"
    name = name.replaceAll(
      RegExp(r'(分类|标签|类型|题材|风格)\s*[:：]\s*[^\s]+', caseSensitive: false),
      ' ',
    );

    // 9. 移除日期/编号后缀：2024-01-01 / 20240101 / No.123 / 编号123
    name = name.replaceAll(
      RegExp(r'\b(19|20)\d{2}[-_]?\d{1,2}[-_]?\d{1,2}\b'),
      ' ',
    );
    name = name.replaceAll(
      RegExp(r'\b(19|20)\d{6,8}\b'),
      ' ',
    );
    name = name.replaceAll(
      RegExp(r'(no\.?|编号|id)\s*[:#]?\s*[0-9]+', caseSensitive: false),
      ' ',
    );

    // 10. 在常见分隔符处截断副标题：
    //     《书名 - 副标题》/《书名: 副标题》/《书名 副标题》/《书名（副标题）》
    //     注意：已在步骤2处理了 (xxx)，这里处理其他分隔符
    //     同时识别"分类词+编号+类别词"作为开头的分类前缀（如 "primary 777 书法类 XXXX" → "XXXX"）
    final prefixEnd = _findClassificationPrefixEnd(name);
    if (prefixEnd != null && prefixEnd > 0 && prefixEnd < name.length) {
      name = name.substring(prefixEnd);
    }

    final separators = [
      r'\s+[-–—－_]\s+',         // 长破折号/连字符
      r'\s*[:：]\s+',            // 中文/英文冒号
      r'\s*[;；]\s+',            // 分号
      r'\s+第\s*[0-9零一二三四五六七八九十百千]+\s*[部卷]',  // 副标题起始"第X部"
      r'\s+vol\.?\s*[0-9]+',     // Vol.xx
    ];
    for (final sep in separators) {
      final match = RegExp(sep, caseSensitive: false).firstMatch(name);
      if (match != null && match.start > 0) {
        name = name.substring(0, match.start);
        break;
      }
    }

    // 11. 移除网站/下载源标识：www.xxx.com / 某站 / @xxx
    name = name.replaceAll(RegExp(r'www\.[^\s]+', caseSensitive: false), ' ');
    name = name.replaceAll(RegExp(r'https?://[^\s]+', caseSensitive: false), ' ');
    name = name.replaceAll(RegExp(r'@\s*[^\s]+'), ' ');

    // 12. 清理：把下划线/点替换为空格（保留书名内部点）
    //     但要避免误伤：1.0 / .NET 这种，先做处理
    name = name.replaceAll(RegExp(r'[_]+'), ' ');
    // 13. 多余的标点
    name = name.replaceAll(RegExp(r'[\u3000]+'), ' ');  // 全角空格
    name = name.replaceAll(RegExp(r'\s+'), ' ');
    name = name.replaceAll(RegExp(r'^[^\u4e00-\u9fa5a-zA-Z0-9]+|[^\u4e00-\u9fa5a-zA-Z0-9]+$'), '');

    final cleaned = name.trim();
    return cleaned.isNotEmpty ? cleaned : p.basenameWithoutExtension(filePath);
  }

  /// 识别"分类前缀"的结束位置。
  /// 模式：位于字符串开头的"分类词（primary/secondary/tertiary/.../primary 等英文序号词或中文类名）
  ///       +（可选编号）+ 中文类别词"+"的组合视为分类前缀。
  /// 例如 "primary 777 书法类 XXXX" → 返回 "书法类 "之后的位置（即指向 "XXXX"）。
  /// 匹配失败返回 null。
  int? _findClassificationPrefixEnd(String input) {
    // 模式1：英文分类词 + 空格 + 数字编号 + 空格 + 中文类别词 + 空格
    //   "primary 777 书法类 XXXX" / "secondary 123 文学类 书名"
    final pattern1 = RegExp(
      r'^\s*(?:primary|secondary|tertiary|quaternary|quinary|senior|junior|advanced|beginner|intermediate)'
      r'\s+\d+\s+'
      r'[\u4e00-\u9fa5]{1,8}类\s+',
      caseSensitive: false,
    );
    final m1 = pattern1.firstMatch(input);
    if (m1 != null) {
      return m1.end;
    }

    // 模式2：英文分类词 + 空格 + 中文类别词 + 空格
    //   "primary 书法类 XXXX" / "secondary 文学类 书名"
    final pattern2 = RegExp(
      r'^\s*(?:primary|secondary|tertiary|quaternary|quinary|senior|junior|advanced|beginner|intermediate)'
      r'\s+[\u4e00-\u9fa5]{1,8}类\s+',
      caseSensitive: false,
    );
    final m2 = pattern2.firstMatch(input);
    if (m2 != null) {
      return m2.end;
    }

    // 模式3：中文类别词 + 空格 + 数字编号 + 空格
    //   "书法类 001 XXXX" / "文学类 123 书名"
    final pattern3 = RegExp(
      r'^\s*[\u4e00-\u9fa5]{1,8}类\s+\d+\s+',
    );
    final m3 = pattern3.firstMatch(input);
    if (m3 != null) {
      return m3.end;
    }

    // 模式4：SAF 缓存产生的下划线分隔格式
    //   "primary_Books_玄幻_三体" → 取最后一段 "三体"
    //   "primary_书法类_001_兰亭序" → 取最后一段 "兰亭序"
    final pattern4 = RegExp(
      r'^\s*(?:primary|secondary|tertiary)_[^_]+(?:_[^_]+)*_',
      caseSensitive: false,
    );
    final m4 = pattern4.firstMatch(input);
    if (m4 != null) {
      return m4.end;
    }

    return null;
  }

  String? _sanitizeString(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final trimmed = value.trim();
    return trimmed.length <= 500 ? trimmed : '${trimmed.substring(0, 497)}...';
  }

  /// 清理从 EPUB 内部元数据读取的标题：
  /// 保留主+副书名（如"三体：地球往事"），仅清理元数据标记、版本号、URL、日期等污染信息。
  String? _sanitizeTitle(String? value) => sanitizeEpubTitle(value);

  // ============================================================
  // 封面处理
  // ============================================================

  Future<String?> _extractCover(String filePath, String ext, String hash) async {
    try {
      switch (ext) {
        case 'epub':
          return await _extractEpubCover(filePath, hash);
        case 'jpg':
        case 'jpeg':
        case 'png':
        case 'gif':
        case 'bmp':
        case 'webp':
          return await _generateImageCover(filePath, hash);
        case 'mp3':
        case 'wav':
        case 'ogg':
        case 'flac':
        case 'aac':
        case 'm4a':
          return await _generateDefaultCover(filePath, hash);
        default:
          return await _generateDefaultCover(filePath, hash);
      }
    } catch (e) {
      _logger.warning('Cover extraction failed: $e');
      return null;
    }
  }

  Future<String?> _extractEpubCover(String filePath, String hash) async {
    try {
      final bytes = await File(filePath).readAsBytes();
      final epub = await EpubReader.openBook(bytes);
      final Image? coverImage = await epub.readCover();

      if (coverImage != null) {
        // 将 Image 编码为 JPG 字节
        final jpgBytes = img.encodeJpg(coverImage);
        if (jpgBytes.isNotEmpty) {
          final coverPath = _coverPath(hash);
          final coverFile = File(coverPath);

          if (!await coverFile.exists()) {
            await coverFile.writeAsBytes(jpgBytes);
            _logger.fine('Cover extracted: $coverPath');
          }

          return coverPath;
        }
      }
    } catch (e) {
      _logger.warning('EPUB cover extraction failed: $e');
    }

    return _generateDefaultCover(filePath, hash);
  }

  Future<String?> _generateImageCover(String filePath, String hash) async {
    final coverPath = _coverPath(hash);
    final coverFile = File(coverPath);
    if (await coverFile.exists()) return coverPath;

    try {
      final bytes = await File(filePath).readAsBytes();
      // 解码原图并缩放到 300x400 作为封面
      final original = img.decodeImage(bytes);
      if (original != null) {
        final thumbnail = img.copyResize(original, width: 300, height: 400);
        final jpgBytes = img.encodeJpg(thumbnail, quality: 80);
        if (jpgBytes.isNotEmpty) {
          await coverFile.writeAsBytes(jpgBytes, flush: true);
          _logger.fine('Image cover generated: $coverPath');
          return coverPath;
        }
      }
    } catch (e) {
      _logger.warning('Image cover generation failed: $e');
    }

    return _generateDefaultCover(filePath, hash);
  }

  Future<String?> _generateDefaultCover(String filePath, String hash) async {
    final coverPath = _coverPath('default_$hash');
    final coverFile = File(coverPath);
    if (await coverFile.exists()) return coverPath;

    // 生成基于书名首字符的默认封面缩略图（300x400，减少内存和 CPU 开销）
    try {
      final title = p.basenameWithoutExtension(filePath);
      // 用 title 哈希选颜色，确保不同书有不同封面
      final hue = (hash.hashCode % 360).abs();
      final color1 = _hslToRgb(hue, 0.45, 0.45);
      final color2 = _hslToRgb((hue + 40) % 360, 0.55, 0.30);

      const w = 300;
      const h = 400;
      final image = img.Image(w, h);

      // 逐行绘制渐变背景
      for (int y = 0; y < h; y++) {
        final t = y / h.toDouble();
        final r = (color1[0] * (1 - t) + color2[0] * t).round().clamp(0, 255);
        final g = (color1[1] * (1 - t) + color2[1] * t).round().clamp(0, 255);
        final b = (color1[2] * (1 - t) + color2[2] * t).round().clamp(0, 255);
        for (int x = 0; x < w; x++) {
          image.setPixelRgba(x, y, r, g, b);
        }
      }

      // 居中绘制首字（白色），位置按比例缩小
      final firstChar = title.isNotEmpty
          ? title.runes.first.toString()
          : '书';
      img.drawString(
        image,
        img.arial_24,
        110,
        160,
        firstChar,
        color: img.Color.fromRgb(255, 255, 255),
      );

      // 在底部画书名（如果有），位置按比例缩小
      if (title.isNotEmpty) {
        final displayTitle = title.length > 16
            ? '${title.substring(0, 15)}…'
            : title;
        img.drawString(
          image,
          img.arial_14,
          15,
          360,
          displayTitle,
          color: img.Color.fromRgb(255, 255, 255),
        );
      }

      final jpgBytes = img.encodeJpg(image, quality: 80);
      if (jpgBytes.isEmpty) {
        _logger.warning('Encoded JPG bytes are empty for: $filePath');
        return null;
      }
      await coverFile.writeAsBytes(jpgBytes, flush: true);
      _logger.fine('Generated default cover: $coverPath');
      return coverPath;
    } catch (e, st) {
      _logger.warning('Default cover generation failed: $e', e, st);
      return null;
    }
  }

  /// HSL 转 RGB（h: 0-360, s/l: 0-1）
  List<int> _hslToRgb(int h, double s, double l) {
    final c = (1 - (2 * l - 1).abs()) * s;
    final x = c * (1 - ((h / 60.0) % 2 - 1).abs());
    final m = l - c / 2;
    double r, g, b;
    if (h < 60) {
      r = c; g = x; b = 0;
    } else if (h < 120) {
      r = x; g = c; b = 0;
    } else if (h < 180) {
      r = 0; g = c; b = x;
    } else if (h < 240) {
      r = 0; g = x; b = c;
    } else if (h < 300) {
      r = x; g = 0; b = c;
    } else {
      r = c; g = 0; b = x;
    }
    return [
      ((r + m) * 255).round().clamp(0, 255),
      ((g + m) * 255).round().clamp(0, 255),
      ((b + m) * 255).round().clamp(0, 255),
    ];
  }

  String _coverPath(String hash) {
    return p.join(_coverDir, '${hash}_cover.jpg');
  }

  Future<void> _refreshDuplicate(
    Book book,
    String filePath,
    String? fileUri,
    String? targetDirectoryId,
  ) async {
    await _db.updateBookFilePath(book.id, filePath);
    if (fileUri != null) await _db.updateBookFileUri(book.id, fileUri);
    if (targetDirectoryId != null) {
      await _db.addBookToDirectory(targetDirectoryId, book.id);
    }
  }

  // ============================================================
  // 搜索索引重建
  // ============================================================

  Future<void> rebuildFullTextIndex() async {
    _logger.info('Rebuilding full-text index...');

    try {
      final allBooks = await _db.getAllBooks();

      final docs = <IndexDocument>[];
      for (final book in allBooks) {
        docs.add(IndexDocument(
          docId: book.id,
          title: book.title,
          author: book.author ?? '',
          body: book.description ?? '',
        ));
      }

      await _searchEngine?.rebuildIndex(docs);
      _logger.info('Full-text index rebuilt with ${docs.length} documents');
    } catch (e) {
      _logger.severe('Failed to rebuild full-text index', e);
    }
  }

  // ============================================================
  // 辅助方法
  // ============================================================

  bool _isSupported(String ext) => supportedExtensions.contains(ext);

  tables.BookFormat _extToFormat(String ext) {
    switch (ext) {
      case 'epub':
        return tables.BookFormat.epub;
      case 'pdf':
        return tables.BookFormat.pdf;
      case 'mobi':
        return tables.BookFormat.mobi;
      case 'azw3':
      case 'azw':
        return tables.BookFormat.azw3;
      case 'txt':
        return tables.BookFormat.txt;
      case 'fb2':
        return tables.BookFormat.fb2;
      case 'djvu':
        return tables.BookFormat.djvu;
      case 'cbr':
      case 'cbz':
      case 'cb7':
      case 'cbt':
        return tables.BookFormat.comic;
      case 'docx':
      case 'doc':
        return tables.BookFormat.docx;
      case 'md':
      case 'markdown':
        return tables.BookFormat.markdown;
      case 'html':
      case 'htm':
      case 'xhtml':
        return tables.BookFormat.html;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'bmp':
      case 'webp':
        return tables.BookFormat.image;
      case 'mp3':
      case 'wav':
      case 'ogg':
      case 'flac':
      case 'aac':
      case 'm4a':
        return tables.BookFormat.audio;
      default:
        return tables.BookFormat.unknown;
    }
  }

  Future<void> dispose() async {
    await _safeFlush();
    await _importController.close();
  }
}

/// 顶层工具函数：清理 EPUB 内部元数据中的标题。
///
/// 保留主+副书名（不截断 `:` `-` `;` 之后的内容），
/// 仅清理元数据标记 `[完]` `【校对】`、作者标记 `作者:xxx` `by xxx`、
/// 版本号 `v1.0` `典藏版`、URL、日期、书名号等污染信息。
String? sanitizeEpubTitle(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  final sanitized = trimmed.length <= 500 ? trimmed : '${trimmed.substring(0, 497)}...';

  var cleaned = sanitized;

  // 1. 移除配对的元数据标记：[完] [校对] [精校] 等
  cleaned = cleaned.replaceAll(RegExp(r'\[[^\]]*\]'), ' ');
  cleaned = cleaned.replaceAll(RegExp(r'【[^】]*】'), ' ');

  // 2. 移除"作者：xxx" / "by xxx xxx" (支持多词作者名)
  cleaned = cleaned.replaceAll(RegExp(r'作者\s*[:：][^\n\r]+'), ' ');
  cleaned = cleaned.replaceAll(RegExp(r'\bby\s+[^\n\r]+$', caseSensitive: false), ' ');

  // 3. 移除版本说明（注：保留"全本"等可能是副标题的词）
  cleaned = cleaned.replaceAll(
    RegExp(
      r'(修订版|增订版|典藏版|纪念版|完整版|未删减版|未删节版|精华版|普及版|'
      r'珍藏版|精装版|平装版|影印版|扫描版|高清版|超清版|简体版|繁体版|'
      r'原版|官方版|正式版|试用版|'
      r'v[0-9]+(?:\.[0-9]+)*|ver(?:sion)?\.?\s*[0-9]+|'
      r'beta|alpha|rc\s*[0-9]*|final)',
      caseSensitive: false,
    ),
    ' ',
  );

  // 4. 移除书名号和括号
  cleaned = cleaned.replaceAll(RegExp(r'[《》〈〉\[\]\(\)]'), '');

  // 5. 移除 URL
  cleaned = cleaned.replaceAll(
    RegExp(r'www\.[^\s]+|https?://[^\s]+', caseSensitive: false),
    ' ',
  );

  // 6. 移除日期
  cleaned = cleaned.replaceAll(
    RegExp(r'\b(19|20)\d{2}[-_]?\d{1,2}[-_]?\d{1,2}\b'),
    ' ',
  );

  // 7. 移除目录路径样式的分类前缀（如 "玄幻/修真/斗破苍穹" → "斗破苍穹"）
  //    仅处理 / 和 \ 这些明确为路径分隔符的字符，不处理 : - ；等标题内合法分隔符
  cleaned = cleaned.replaceAll('\\', '/');
  final slashParts = cleaned
      .split('/')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (slashParts.length > 1) {
    cleaned = slashParts.last;
  }

  // 8. 空白规整
  cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();

  return cleaned.isNotEmpty ? cleaned : sanitized;
}

// ============================================================
// 内部类型
// ============================================================

final class _BookMetadata {
  final String title;
  final String? author;
  final String? description;
  final String? publisher;
  final String? isbn;
  final String? language;
  final int? pageCount;

  const _BookMetadata({
    required this.title,
    this.author,
    this.description,
    this.publisher,
    this.isbn,
    this.language,
    this.pageCount,
  });
}

final class _EpubProcessResult {
  final _BookMetadata metadata;
  final String? coverPath;
  const _EpubProcessResult({required this.metadata, this.coverPath});
}

