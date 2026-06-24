import 'dart:async';
import 'dart:io' show File;

import 'package:drift/drift.dart' show Value;
import 'package:epubx/epubx.dart' show EpubReader, Image;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:logging/logging.dart';

import '../database/database.dart';
import '../database/tables.dart' as tables;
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
  final SearchEngine _searchEngine;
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
    required SearchEngine searchEngine,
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
    String? targetBookshelfId,
    List<String>? tags,
    ImportProgressCallback? onProgress,
    String? cachedHash,
  }) async {
    final ext = PlatformPath.extension(filePath).toLowerCase();
    if (!_isSupported(ext)) {
      _logger.warning('Unsupported format: $ext ($filePath)');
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
        onProgress?.call(const ImportProgress(
          total: 1, completed: 1, succeeded: 0, failed: 1, duplicates: 0,
        ));
        return null;
      }

      try {
        final existing = await _db.getBookByHash(hash);
        if (existing != null) {
          _logger.fine('Duplicate book, skipping: ${existing.title}');
          onProgress?.call(const ImportProgress(
            total: 1, completed: 1, succeeded: 0, failed: 0, duplicates: 1,
          ));
          return existing;
        }
      } catch (e) {
        _logger.warning('DB hash lookup failed: $e');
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
      } else {
        metadata = await _parseMetadata(filePath, ext);
        coverPath = await _extractCover(filePath, ext, hash);
      }

      // 5. 写入数据库
      final bookId = await _insertBookToDb(
        title: metadata.title,
        author: metadata.author,
        description: metadata.description,
        publisher: metadata.publisher,
        isbn: metadata.isbn,
        language: metadata.language ?? 'zh',
        format: format,
        filePath: filePath,
        fileSize: fileSize,
        fileHash: hash,
        coverPath: coverPath,
        pageCount: metadata.pageCount,
      );

      if (bookId == null) {
        _logger.severe('Failed to insert book: $filePath');
        onProgress?.call(const ImportProgress(
          total: 1, completed: 1, succeeded: 0, failed: 1, duplicates: 0,
        ));
        return null;
      }

      // 6. 获取完整的 Book 对象
      // 注意：_insertBookToDb 返回 SQLite rowid（int → string），
      // 但 Book.id 是 UUID 字符串，不能用 rowid 查。
      // 改用文件哈希（已在上方计算）获取完整 Book。
      final book = await _db.getBookByHash(hash);
      if (book == null) {
        _logger.severe('Failed to load book after insert (hash: $hash)');
        return null;
      }

      // 7. 关联书架
      if (targetBookshelfId != null) {
        try {
          await _db.addBookToBookshelf(targetBookshelfId, book.id);
        } catch (e) {
          _logger.warning('Failed to add to bookshelf: $e');
        }
      }

      // 8. 关联标签
      if (tags != null && tags.isNotEmpty) {
        for (final tagName in tags) {
          try {
            final tag = await _db.getTagByName(tagName);
            if (tag != null) {
              await _db.addTagToBook(tag.id, bookId);
            }
          } catch (e) {
            _logger.warning('Failed to add tag $tagName: $e');
          }
        }
      }

      // 9. 更新搜索索引
      try {
        await _searchEngine.addDocument(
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

      _logger.info('Imported: ${book.title} ($bookId)');
      _importController.add(const ImportProgress(
        total: 1, completed: 1, succeeded: 1, failed: 0, duplicates: 0,
      ));

      return book;
    } catch (e, stack) {
      _logger.severe('Failed to import $filePath', e, stack);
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
    String? targetBookshelfId,
    int concurrency = 4,
    ImportProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    final total = files.length;
    int succeeded = 0;
    int failed = 0;
    int duplicates = 0;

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

      final futures = batch.map((f) async {
        try {
          // 再利用缓存的哈希做去重
          if (f.cachedHash != null) {
            try {
              final existing = await _db.getBookByHash(f.cachedHash!);
              if (existing != null) {
                return _BatchResult(status: _BatchStatus.duplicate, book: existing);
              }
            } catch (_) {}
          }

          final book = await importSingleFile(
            f.filePath,
            targetBookshelfId: targetBookshelfId,
            cachedHash: f.cachedHash,
          );
          if (book != null) {
            return _BatchResult(status: _BatchStatus.success, book: book);
          }
          return _BatchResult(status: _BatchStatus.failed);
        } catch (_) {
          return _BatchResult(status: _BatchStatus.failed);
        }
      });

      final results = await Future.wait(futures);

      for (final r in results) {
        switch (r.status) {
          case _BatchStatus.success:
            succeeded++;
          case _BatchStatus.duplicate:
            duplicates++;
          case _BatchStatus.failed:
            failed++;
        }
      }

      // completed = 已处理（含本批 + 预哈希阶段失败的）
      final completed = i + batch.length;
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
            if (metadata.title != null && metadata.title!.isNotEmpty) {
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
            await _searchEngine.addDocument(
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
    String? targetBookshelfId,
    ImportProgressCallback? onProgress,
    CancelToken? cancelToken,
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
        targetBookshelfId: targetBookshelfId,
        concurrency: opts.concurrency,
        onProgress: onProgress,
        cancelToken: cancelToken,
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

    // 3. 补充失败明细：扫描到但最终未成功导入的文件给出原因。
    //    importBatch 目前只回传计数，这里通过对比数据库已导入的 hash
    //    重建原因（无法从 importBatch 拿到逐文件状态）。
    //    为保持简单：把所有 failed 计数归因到「导入失败」，再标注一个汇总项；
    //    逐文件明细由 importBatch 内部 future 抛错时无法捕获，故采用聚合方式。
    final failedDetails = <FailedFile>[];
    if (result.failed > 0) {
      for (final f in scanned) {
        if (f.cachedHash == null) continue;
        // 该文件已计算出 hash，检查是否未入库 → 视为失败
        try {
          final existing = await _db.getBookByHash(f.cachedHash!);
          if (existing == null) {
            failedDetails.add(FailedFile(
              filePath: f.filePath,
              reason: '导入失败（格式解析或写入错误）',
            ));
          }
        } catch (e) {
          failedDetails.add(FailedFile(filePath: f.filePath, reason: '数据库查询失败: $e'));
        }
        if (failedDetails.length >= result.failed) break;
      }
    }

    // 4. 刷盘缓存
    await _safeFlush();

    return result.copyWith(failedFiles: failedDetails);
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
    String? targetBookshelfId,
    ImportProgressCallback? onProgress,
    CancelToken? cancelToken,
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
      targetBookshelfId: targetBookshelfId,
      onProgress: onProgress,
      cancelToken: cancelToken,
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
          final headerBytes = await raf.read(4096);
          final header = String.fromCharCodes(headerBytes);
          final titleMatch = RegExp(r'/Title\s*\(([^)]+)\)').firstMatch(header);
          if (titleMatch != null) {
            title = titleMatch.group(1);
          }
          final authorMatch = RegExp(r'/Author\s*\(([^)]+)\)').firstMatch(header);
          if (authorMatch != null) {
            author = authorMatch.group(1);
          }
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
    return trimmed.length <= 500 ? trimmed : trimmed.substring(0, 497) + '...';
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

  // ============================================================
  // 数据库写入
  // ============================================================

  Future<String?> _insertBookToDb({
    required String title,
    String? author,
    String? description,
    String? publisher,
    String? isbn,
    required String language,
    required tables.BookFormat format,
    required String filePath,
    required int fileSize,
    required String fileHash,
    String? coverPath,
    int? pageCount,
    DateTime? publishedAt,
  }) async {
    try {
      final id = await _db.insertBook(BooksCompanion.insert(
        title: title,
        author: Value.absentIfNull(author),
        description: Value.absentIfNull(description),
        publisher: Value.absentIfNull(publisher),
        isbn: Value.absentIfNull(isbn),
        language: Value(language),
        format: format,
        filePath: filePath,
        fileSize: fileSize,
        fileHash: fileHash,
        coverPath: Value.absentIfNull(coverPath),
        pageCount: Value.absentIfNull(pageCount),
        publishedAt: Value.absentIfNull(publishedAt),
      ));
      return id.toString();
    } catch (e) {
      _logger.severe('Failed to insert book into DB: $title', e);
      return null;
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

      await _searchEngine.rebuildIndex(docs);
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
  final sanitized = trimmed.length <= 500 ? trimmed : trimmed.substring(0, 497) + '...';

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

enum _BatchStatus { success, failed, duplicate }

final class _BatchResult {
  final _BatchStatus status;
  final Book? book;
  const _BatchResult({required this.status, this.book});
}

final class _EpubProcessResult {
  final _BookMetadata metadata;
  final String? coverPath;
  const _EpubProcessResult({required this.metadata, this.coverPath});
}

