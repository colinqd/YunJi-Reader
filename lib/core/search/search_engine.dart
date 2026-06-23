import 'dart:async';
import 'dart:convert' show json;
import 'dart:ffi';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:ffi/ffi.dart';
import 'package:logging/logging.dart';

import '../database/database.dart';
import '../../ffi/native_runtime.dart';

final _logger = Logger('SearchEngine');

// ============================================================
// 公共类型
// ============================================================

final class SearchResult {
  final String bookId;
  final double score;
  final String title;
  final String? author;
  final String? snippet;
  final String? coverPath;
  final int? pageCount;
  final String? format;

  const SearchResult({
    required this.bookId,
    required this.score,
    required this.title,
    this.author,
    this.snippet,
    this.coverPath,
    this.pageCount,
    this.format,
  });

  factory SearchResult.fromJson(Map<String, dynamic> json) {
    return SearchResult(
      bookId: json['book_id'] as String,
      score: (json['score'] as num).toDouble(),
      title: json['title'] as String,
      author: json['author'] as String?,
      snippet: json['snippet'] as String?,
      coverPath: json['cover_path'] as String?,
      pageCount: (json['page_count'] as num?)?.toInt(),
      format: json['format'] as String?,
    );
  }
}

final class IndexDocument {
  final String docId;
  final String title;
  final String author;
  final String body;

  const IndexDocument({
    required this.docId,
    required this.title,
    required this.author,
    required this.body,
  });
}

// ============================================================
// 搜索引擎抽象接口
// ============================================================

abstract class SearchEngine {
  bool get isInitialized;

  Future<void> initialize(String indexPath);

  Future<void> addDocument({
    required String docId,
    required String title,
    required String author,
    required String body,
  });

  Future<void> addDocuments(List<IndexDocument> docs);

  Future<List<SearchResult>> search(
    String query, {
    int limit,
    int offset,
  });

  Future<void> deleteDocument(String docId);

  Future<void> commit();

  Future<void> rebuildIndex(List<IndexDocument> allDocs);

  Future<void> dispose();
}

// ============================================================
// Tantivy FFI 绑定设计（编译时 FFI）
// ============================================================
//
// Rust 侧导出 C ABI 函数：
//
// ```rust
// // tantivy_bridge/src/lib.rs
// use std::ffi::{CStr, CString};
// use std::os::raw::c_char;
// use tantivy::{
//     collector::TopDocs, query::QueryParser, schema::*,
//     Index, IndexWriter, ReloadPolicy, TantivyDocument, doc,
// };
// use jieba_rs::Jieba;
//
// static mut INDEX: Option<Index> = None;
// static mut WRITER: Option<IndexWriter> = None;
// static mut JIEBA: Option<Jieba> = None;
//
// #[no_mangle] pub extern "C" fn tantivy_init(
//     index_path: *const c_char) -> i32 { ... }
// #[no_mangle] pub extern "C" fn tantivy_add_document(
//     doc_id: *const c_char, title: *const c_char,
//     author: *const c_char, body: *const c_char) -> i32 { ... }
// #[no_mangle] pub extern "C" fn tantivy_search(
//     query_str: *const c_char,
//     result_json: *mut *mut c_char,
//     result_len: *mut i32) -> i32 { ... }
// #[no_mangle] pub extern "C" fn tantivy_delete_document(
//     doc_id: *const c_char) -> i32 { ... }
// #[no_mangle] pub extern "C" fn tantivy_commit() -> i32 { ... }
// #[no_mangle] pub extern "C" fn tantivy_free_string(
//     s: *mut c_char) { ... }
// ```

typedef _TantivyInitNative = Int32 Function(Pointer<Utf8> indexPath);
typedef _TantivyInitDart = int Function(Pointer<Utf8> indexPath);

typedef _TantivyAddDocNative = Int32 Function(
  Pointer<Utf8> docId,
  Pointer<Utf8> title,
  Pointer<Utf8> author,
  Pointer<Utf8> body,
);
typedef _TantivyAddDocDart = int Function(
  Pointer<Utf8> docId,
  Pointer<Utf8> title,
  Pointer<Utf8> author,
  Pointer<Utf8> body,
);

typedef _TantivySearchNative = Int32 Function(
  Pointer<Utf8> queryStr,
  Pointer<Pointer<Utf8>> resultJson,
  Pointer<Int32> resultLen,
);
typedef _TantivySearchDart = int Function(
  Pointer<Utf8> queryStr,
  Pointer<Pointer<Utf8>> resultJson,
  Pointer<Int32> resultLen,
);

typedef _TantivyDeleteDocNative = Int32 Function(Pointer<Utf8> docId);
typedef _TantivyDeleteDocDart = int Function(Pointer<Utf8> docId);

typedef _TantivyCommitNative = Int32 Function();
typedef _TantivyCommitDart = int Function();

typedef _TantivyFreeStringNative = Void Function(Pointer<Utf8> s);
typedef _TantivyFreeStringDart = void Function(Pointer<Utf8> s);

// ============================================================
// Tantivy 搜索引擎（FFI 绑定）
// ============================================================

final class TantivySearchEngine implements SearchEngine {
  // 保留供引擎重建使用
  // ignore: unused_field
  final AppDatabase _db;
  // ignore: unused_field
  final String _indexDir;

  bool _isInitialized = false;
  int _pendingAdds = 0;
  Timer? _autoCommitTimer;
  DynamicLibrary? _lib;

  late final _TantivyInitDart? _init;
  late final _TantivyAddDocDart? _addDoc;
  late final _TantivySearchDart? _search;
  late final _TantivyDeleteDocDart? _deleteDoc;
  late final _TantivyCommitDart? _commit;
  late final _TantivyFreeStringDart? _freeString;

  TantivySearchEngine(this._db, this._indexDir);

  @override
  bool get isInitialized => _isInitialized;

  @override
  Future<void> initialize(String indexPath) async {
    // 检查原生库是否可用。若不可用则静默跳过（Android 端未编译 native_core）。
    if (!NativeRuntime.isAvailable) {
      _logger.info(
        'Tantivy FFI library not available on this platform; '
        'search functionality will be disabled.',
      );
      _isInitialized = false;
      return;
    }
    try {
      _lib = _loadLibrary();

      _init = _lib!.lookupFunction<_TantivyInitNative, _TantivyInitDart>(
        'tantivy_init',
      );
      _addDoc = _lib!.lookupFunction<_TantivyAddDocNative, _TantivyAddDocDart>(
        'tantivy_add_document',
      );
      _search = _lib!.lookupFunction<_TantivySearchNative, _TantivySearchDart>(
        'tantivy_search',
      );
      _deleteDoc = _lib!.lookupFunction<
              _TantivyDeleteDocNative, _TantivyDeleteDocDart>(
          'tantivy_delete_document');
      _commit = _lib!.lookupFunction<_TantivyCommitNative, _TantivyCommitDart>(
        'tantivy_commit',
      );
      _freeString = _lib!.lookupFunction<
              _TantivyFreeStringNative, _TantivyFreeStringDart>(
          'tantivy_free_string');

      final indexPathPtr = indexPath.toNativeUtf8();
      final result = _init!(indexPathPtr);
      calloc.free(indexPathPtr);

      _isInitialized = result == 0;
      if (_isInitialized) {
        _logger.info('Tantivy engine initialized at $indexPath');
        _startAutoCommit();
      } else {
        _logger.warning('Tantivy init failed with code $result');
      }
    } catch (e) {
      _logger.severe('Tantivy initialization failed', e);
      _isInitialized = false;
    }
  }

  DynamicLibrary _loadLibrary() {
    if (Platform.isAndroid) {
      return DynamicLibrary.open('libtantivy_bridge.so');
    } else if (Platform.isWindows) {
      return DynamicLibrary.open('tantivy_bridge.dll');
    } else if (Platform.isLinux) {
      return DynamicLibrary.open('libtantivy_bridge.so');
    } else if (Platform.isMacOS) {
      return DynamicLibrary.open('libtantivy_bridge.dylib');
    }
    throw UnsupportedError('Unsupported platform for Tantivy FFI');
  }

  @override
  Future<void> addDocument({
    required String docId,
    required String title,
    required String author,
    required String body,
  }) async {
    if (!_isInitialized || _addDoc == null) return;

    final docIdPtr = docId.toNativeUtf8();
    final titlePtr = title.toNativeUtf8();
    final authorPtr = author.toNativeUtf8();
    final bodyPtr = body.toNativeUtf8();

    try {
      _addDoc(docIdPtr, titlePtr, authorPtr, bodyPtr);
      _pendingAdds++;

      if (_pendingAdds >= 5) {
        await commit();
      }
    } catch (e) {
      _logger.warning('Tantivy addDocument failed: $e');
    } finally {
      calloc.free(docIdPtr);
      calloc.free(titlePtr);
      calloc.free(authorPtr);
      calloc.free(bodyPtr);
    }
  }

  @override
  Future<void> addDocuments(List<IndexDocument> docs) async {
    for (final doc in docs) {
      await addDocument(
        docId: doc.docId,
        title: doc.title,
        author: doc.author,
        body: doc.body,
      );
    }
    await commit();
  }

  @override
  Future<List<SearchResult>> search(
    String query, {
    int limit = 20,
    int offset = 0,
  }) async {
    if (!_isInitialized || _search == null) return [];

    final queryPtr = query.toNativeUtf8();
    final resultJsonPtr = calloc<Pointer<Utf8>>();
    final resultLenPtr = calloc<Int32>();

    try {
      final code = _search(queryPtr, resultJsonPtr, resultLenPtr);

      if (code != 0) {
        _logger.warning('Tantivy search returned code $code');
        return [];
      }

      final jsonLen = resultLenPtr.value;
      final jsonStr = resultJsonPtr.value.toDartString(length: jsonLen);
      _freeString?.call(resultJsonPtr.value);

      if (jsonStr.isEmpty) return [];

      final List<dynamic> jsonList = json.decode(jsonStr) as List<dynamic>;
      return jsonList
          .map((e) => SearchResult.fromJson(e as Map<String, dynamic>))
          .skip(offset)
          .take(limit)
          .toList();
    } catch (e) {
      _logger.warning('Tantivy search error: $e');
      return [];
    } finally {
      calloc.free(queryPtr);
      calloc.free(resultJsonPtr);
      calloc.free(resultLenPtr);
    }
  }

  @override
  Future<void> deleteDocument(String docId) async {
    if (!_isInitialized || _deleteDoc == null) return;

    final ptr = docId.toNativeUtf8();
    try {
      _deleteDoc(ptr);
    } catch (e) {
      _logger.warning('Tantivy deleteDocument failed: $e');
    } finally {
      calloc.free(ptr);
    }
  }

  @override
  Future<void> commit() async {
    if (!_isInitialized || _commit == null) return;

    try {
      _commit();
      _pendingAdds = 0;
    } catch (e) {
      _logger.warning('Tantivy commit failed: $e');
    }
  }

  @override
  Future<void> rebuildIndex(List<IndexDocument> allDocs) async {
    if (!_isInitialized) return;

    // 在 Rust 侧实现：删除旧索引 → 批量写入新文档 → commit
    for (final doc in allDocs) {
      await addDocument(
        docId: doc.docId,
        title: doc.title,
        author: doc.author,
        body: doc.body,
      );
    }
    await commit();
    _logger.info('Tantivy index rebuilt with ${allDocs.length} documents');
  }

  void _startAutoCommit() {
    _autoCommitTimer?.cancel();
    _autoCommitTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) async {
        if (_pendingAdds > 0) {
          await commit();
        }
      },
    );
  }

  @override
  Future<void> dispose() async {
    _autoCommitTimer?.cancel();
    _autoCommitTimer = null;
    await commit();
    _isInitialized = false;
    _lib = null;
    _logger.info('Tantivy engine disposed');
  }
}

// ============================================================
// 纯 Dart 回退搜索引擎（当 Tantivy FFI 不可用时）
// ============================================================

final class DartFallbackSearchEngine implements SearchEngine {
  final AppDatabase _db;

  bool _isInitialized = false;

  // 倒排索引
  final Map<String, Map<String, int>> _invertedIndex = {};
  final Map<String, _DocInfo> _docStore = {};

  DartFallbackSearchEngine(this._db);

  @override
  bool get isInitialized => _isInitialized;

  @override
  Future<void> initialize(String indexPath) async {
    _isInitialized = true;
    _logger.info('DartFallbackSearchEngine initialized');

    // 从数据库加载已有书籍建立索引
    try {
      final books = await _db.getAllBooks();
      for (final book in books) {
        await addDocument(
          docId: book.id,
          title: book.title,
          author: book.author ?? '',
          body: book.description ?? '',
        );
      }
      _logger.info('Loaded ${books.length} books into fallback index');
    } catch (e) {
      _logger.warning('Failed to load existing books for index: $e');
    }
  }

  @override
  Future<void> addDocument({
    required String docId,
    required String title,
    required String author,
    required String body,
  }) async {
    final text = '$title $author $body';
    final tokens = _tokenize(text);
    final termFreq = <String, int>{};

    for (final token in tokens) {
      termFreq[token] = (termFreq[token] ?? 0) + 1;
    }

    _docStore[docId] = _DocInfo(
      docId: docId,
      title: title,
      author: author,
      body: body,
      termFreq: termFreq,
    );

    for (final entry in termFreq.entries) {
      _invertedIndex.putIfAbsent(entry.key, () => {});
      final docMap = _invertedIndex[entry.key]!;
      docMap[docId] = (docMap[docId] ?? 0) + entry.value;
    }

  }

  @override
  Future<void> addDocuments(List<IndexDocument> docs) async {
    for (final doc in docs) {
      await addDocument(
        docId: doc.docId,
        title: doc.title,
        author: doc.author,
        body: doc.body,
      );
    }
  }

  @override
  Future<List<SearchResult>> search(
    String query, {
    int limit = 20,
    int offset = 0,
  }) async {
    if (!_isInitialized) return [];

    final queryTokens = _tokenize(query);
    if (queryTokens.isEmpty) return [];

    // BM25 风格评分
    final scores = <String, double>{};
    final k1 = 1.2;
    final b = 0.75;
    final totalDocs = _docStore.length.toDouble();

    // 计算平均文档长度
    double avgDocLen = 0;
    if (_docStore.isNotEmpty) {
      int totalLen = 0;
      for (final doc in _docStore.values) {
        int len = 0;
        for (final v in doc.termFreq.values) {
          len += v;
        }
        totalLen += len;
      }
      avgDocLen = totalLen / _docStore.length;
    }

    for (final token in queryTokens) {
      final postingList = _invertedIndex[token];
      if (postingList == null || postingList.isEmpty) continue;

      final df = postingList.length.toDouble();
      final idf = _idf(totalDocs, df);

      for (final entry in postingList.entries) {
        final docId = entry.key;
        final tf = entry.value.toDouble();
        final doc = _docStore[docId];
        if (doc == null) continue;

        int docLen = 0;
        for (final v in doc.termFreq.values) {
          docLen += v;
        }

        final docLenNorm = docLen.toDouble() / (avgDocLen > 0 ? avgDocLen : 1.0);
        final bm25Score = idf * (tf * (k1 + 1)) / (tf + k1 * (1 - b + b * docLenNorm));

        scores[docId] = (scores[docId] ?? 0.0) + bm25Score;
      }
    }

    // 按最近阅读时间排序（作为次要排序因子）
    final timeSorted = scores.keys.toList();
    try {
      for (final docId in timeSorted) {
        final book = await _db.getBookById(docId);
        if (book?.lastReadAt != null) {
          final recency = book!.lastReadAt!
              .millisecondsSinceEpoch
              .toDouble() /
              1000000000000.0;
          scores[docId] = (scores[docId] ?? 0.0) + recency * 0.01;
        }
      }
    } catch (_) {}

    final sorted = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final results = <SearchResult>[];
    for (final entry in sorted.skip(offset).take(limit)) {
      final info = _docStore[entry.key];
      if (info != null) {
        Book? book;
        try {
          book = await _db.getBookById(entry.key);
        } catch (_) {}
        results.add(SearchResult(
          bookId: entry.key,
          score: entry.value,
          title: info.title,
          author: info.author,
          snippet: _generateSnippet(info.body, query),
          coverPath: book?.coverPath,
          pageCount: book?.pageCount,
          format: book?.format.name,
        ));
      }
    }

    return results;
  }

  @override
  Future<void> deleteDocument(String docId) async {
    _docStore.remove(docId);
    for (final posting in _invertedIndex.values) {
      posting.remove(docId);
    }
  }

  @override
  Future<void> commit() async {}

  @override
  Future<void> rebuildIndex(List<IndexDocument> allDocs) async {
    _invertedIndex.clear();
    _docStore.clear();

    for (final doc in allDocs) {
      await addDocument(
        docId: doc.docId,
        title: doc.title,
        author: doc.author,
        body: doc.body,
      );
    }

    _logger.info('Fallback index rebuilt with ${allDocs.length} documents');
  }

  @override
  Future<void> dispose() async {
    _invertedIndex.clear();
    _docStore.clear();
    _isInitialized = false;
    _logger.info('DartFallbackSearchEngine disposed');
  }

  // ============================================================
  // 分词
  // ============================================================

  List<String> _tokenize(String text) {
    if (text.isEmpty) return [];

    final cleaned = text
        .toLowerCase()
        .replaceAll(RegExp(r'[^\w\u4e00-\u9fff]'), ' ');

    final words = <String>[];
    final chineseChars = <String>[];

    for (final rune in cleaned.runes) {
      final char = String.fromCharCode(rune);
      if (RegExp(r'[\u4e00-\u9fff]').hasMatch(char)) {
        chineseChars.add(char);
      } else {
        if (chineseChars.isNotEmpty) {
          _addChineseBigrams(chineseChars, words);
          chineseChars.clear();
        }
      }
    }
    if (chineseChars.isNotEmpty) {
      _addChineseBigrams(chineseChars, words);
    }

    final englishWords = cleaned
        .split(RegExp(r'\s+'))
        .where((w) => w.length >= 2 && w.length <= 40)
        .toList();
    words.addAll(englishWords);

    return words;
  }

  void _addChineseBigrams(List<String> chars, List<String> output) {
    for (int i = 0; i < chars.length; i++) {
      output.add(chars[i]);
      if (i < chars.length - 1) {
        output.add(chars[i] + chars[i + 1]);
      }
    }
  }

  // ============================================================
  // 评分辅助
  // ============================================================

  double _idf(double totalDocs, double docsWithTerm) {
    if (totalDocs <= 0 || docsWithTerm <= 0) return 0;
    final ratio = (totalDocs - docsWithTerm + 0.5) / (docsWithTerm + 0.5) + 1.0;
    return ratio > 0 ? math.log(ratio) / math.ln2 : 0.0;
  }

  String? _generateSnippet(String body, String query) {
    if (body.isEmpty || query.isEmpty) return null;

    final queryLower = query.toLowerCase();
    final bodyLower = body.toLowerCase();
    final idx = bodyLower.indexOf(queryLower);

    if (idx < 0) {
      if (body.length <= 200) return body;
      return '${body.substring(0, 197)}...';
    }

    final start = (idx - 50).clamp(0, body.length);
    final end = (idx + query.length + 100).clamp(0, body.length);
    final prefix = start > 0 ? '...' : '';
    final suffix = end < body.length ? '...' : '';

    return '$prefix${body.substring(start, end)}$suffix';
  }

  // ============================================================
  // 统计
  // ============================================================

  int get documentCount => _docStore.length;
  int get termCount => _invertedIndex.length;
}

// ============================================================
// 内部类型
// ============================================================

final class _DocInfo {
  final String docId;
  final String title;
  final String author;
  final String body;
  final Map<String, int> termFreq;

  const _DocInfo({
    required this.docId,
    required this.title,
    required this.author,
    required this.body,
    required this.termFreq,
  });
}