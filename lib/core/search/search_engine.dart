import 'dart:async';
import 'dart:math' as math;

import 'package:drift/drift.dart' show TableUpdate, TableUpdateQuery;

import '../database/database.dart';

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
// 书籍元数据搜索（标题、作者、简介）
// ============================================================

final class DartFallbackSearchEngine implements SearchEngine {
  final AppDatabase _db;

  bool _isInitialized = false;
  Future<void>? _initialization;
  Future<void>? _refresh;
  StreamSubscription<Set<TableUpdate>>? _bookUpdates;
  int _revision = 0;
  int _indexedRevision = -1;

  // 查询使用同一份数据库快照的索引、阅读时间和展示信息。
  Map<String, Book> _booksById = {};
  final Map<String, Map<String, int>> _invertedIndex = {};
  final Map<String, _DocInfo> _docStore = {};
  int _totalDocLength = 0;

  DartFallbackSearchEngine(this._db);

  @override
  bool get isInitialized => _isInitialized;

  @override
  Future<void> initialize(String indexPath) => _initialization ??= _initialize();

  Future<void> _initialize() async {
    _bookUpdates = _db.tableUpdates(TableUpdateQuery.onTable(_db.books)).listen(
      (_) => _revision++,
    );
    try {
      await _refreshIfNeeded();
      _isInitialized = true;
    } catch (_) {
      await _bookUpdates?.cancel();
      _bookUpdates = null;
      _initialization = null;
      rethrow;
    }
  }

  Future<void> _refreshIfNeeded() async {
    // 合并并发查询的刷新；若读取期间又有写入，则重新读取。
    while (_indexedRevision != _revision) {
      await (_refresh ??= _loadBooks().whenComplete(() {
        _refresh = null;
      }));
    }
  }

  Future<void> _loadBooks() async {
    final revision = _revision;
    final books = await _db.getAllBooks();
    if (revision != _revision) return;

    final byId = {for (final book in books) book.id: book};
    final removed = _docStore.keys.where((id) => !byId.containsKey(id)).toList();
    for (final id in removed) {
      _removeDocument(id);
    }
    for (final book in books) {
      _upsertDocument(
        book.id,
        book.title,
        book.author ?? '',
        book.description ?? '',
      );
    }
    _booksById = byId;
    _indexedRevision = revision;
  }

  Future<void> rebuildFromDatabase() async {
    ++_revision;
    await _refreshIfNeeded();
  }

  @override
  Future<void> addDocument({
    required String docId,
    required String title,
    required String author,
    required String body,
  }) async {
    _upsertDocument(docId, title, author, body);
  }

  void _upsertDocument(String docId, String title, String author, String body) {
    final old = _docStore[docId];
    if (old != null &&
        old.title == title &&
        old.author == author &&
        old.body == body) {
      return;
    }
    _removeDocument(docId);

    final tokens = _tokenize('$title $author $body');
    final termFreq = <String, int>{};
    for (final token in tokens) {
      termFreq[token] = (termFreq[token] ?? 0) + 1;
    }

    _docStore[docId] = _DocInfo(
      title: title,
      author: author,
      body: body,
      length: tokens.length,
      terms: termFreq.keys.toList(),
    );
    _totalDocLength += tokens.length;
    for (final entry in termFreq.entries) {
      _invertedIndex.putIfAbsent(entry.key, () => {})[docId] = entry.value;
    }
  }

  @override
  Future<void> addDocuments(List<IndexDocument> docs) async {
    for (final doc in docs) {
      _upsertDocument(doc.docId, doc.title, doc.author, doc.body);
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

    // 等待已提交的数据库变更触发的单次快照刷新。
    await _refreshIfNeeded();
    if (!_isInitialized || _docStore.isEmpty) return [];

    // BM25 风格评分
    final scores = <String, double>{};
    const k1 = 1.2;
    const b = 0.75;
    final totalDocs = _docStore.length.toDouble();
    final avgDocLen = _totalDocLength / totalDocs;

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

        final docLenNorm = doc.length / avgDocLen;
        final bm25Score = idf * (tf * (k1 + 1)) / (tf + k1 * (1 - b + b * docLenNorm));

        scores[docId] = (scores[docId] ?? 0.0) + bm25Score;
      }
    }

    // 按最近阅读时间排序（作为次要排序因子）
    scores.updateAll((docId, score) {
      final lastRead = _booksById[docId]?.lastReadAt;
      if (lastRead == null) return score;
      return score + lastRead.millisecondsSinceEpoch / 1000000000000.0 * 0.01;
    });

    final sorted = scores.entries.toList()
      ..sort((a, b) {
        final byScore = b.value.compareTo(a.value);
        return byScore != 0 ? byScore : a.key.compareTo(b.key);
      });

    return sorted.skip(offset).take(limit).map((entry) {
      final info = _docStore[entry.key]!;
      final book = _booksById[entry.key];
      return SearchResult(
        bookId: entry.key,
        score: entry.value,
        title: info.title,
        author: info.author,
        snippet: _generateSnippet(info.body, query),
        coverPath: book?.coverPath,
        pageCount: book?.pageCount,
        format: book?.format.name,
      );
    }).toList();
  }

  @override
  Future<void> deleteDocument(String docId) async {
    _removeDocument(docId);
  }

  void _removeDocument(String docId) {
    final info = _docStore.remove(docId);
    if (info == null) return;
    _totalDocLength -= info.length;
    for (final term in info.terms) {
      final posting = _invertedIndex[term]!;
      posting.remove(docId);
      if (posting.isEmpty) _invertedIndex.remove(term);
    }
  }

  @override
  Future<void> commit() async {}

  @override
  Future<void> rebuildIndex(List<IndexDocument> allDocs) async {
    _clearIndex();
    await addDocuments(allDocs);
  }

  @override
  Future<void> dispose() async {
    await _initialization;
    _isInitialized = false;
    await _bookUpdates?.cancel();
    await _refresh;
    _bookUpdates = null;
    _initialization = null;
    _indexedRevision = -1;
    _booksById = {};
    _clearIndex();
  }

  void _clearIndex() {
    _invertedIndex.clear();
    _docStore.clear();
    _totalDocLength = 0;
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
  final String title;
  final String author;
  final String body;
  final int length;
  final List<String> terms;

  const _DocInfo({
    required this.title,
    required this.author,
    required this.body,
    required this.length,
    required this.terms,
  });
}