import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderSliverMultiBoxAdaptor;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as image_lib;
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/database/database.dart' hide Directory;
import '../../core/platform/platform_path.dart' show PlatformPath;
import '../../core/reader/comic_reader.dart' as comic_engine;
import '../../core/reader/epub_reader.dart' as epub_engine;
import '../../core/reader/fb2_reader.dart' as fb2_engine;
import '../../core/reader/kindle_reader.dart' as kindle_engine;
import '../../core/reader/ocr_reflow_service.dart' as ocr_service;
import '../../core/reader/pdf_text_extractor.dart' as pdf_engine;
import '../../core/reader/reading_position.dart';
import '../../core/reader/reader_exception.dart';
import '../../core/reader/tts_service.dart';
import '../../core/reader/txt_reader.dart' as txt_engine;
import '../../core/reader/docx_reader.dart' as docx_engine;
import '../../core/reader/encoding_service.dart';
import '../../models/book.dart';
import '../../models/reader_content.dart';
import '../../models/reader_settings.dart';
import '../../state/library_state.dart';
import '../widgets/reader_controls.dart';
import '../widgets/pro_unlock.dart';
import '../widgets/toc_drawer.dart';
import '../widgets/text_selection_toolbar.dart' show pickHighlightColor;
import '../widgets/encoding_dialog.dart' as encoding_dialog;

class ReaderPage extends ConsumerStatefulWidget {
  final String bookId;

  /// 播放列表上下文：从哪个列表打开（用于连续播放）
  final String? playlistId;

  /// 打开后是否自动开始播放/朗读
  final bool autoplay;

  const ReaderPage({
    super.key,
    required this.bookId,
    this.playlistId,
    this.autoplay = false,
  });

  @override
  ConsumerState<ReaderPage> createState() => _ReaderPageState();
}

/// 播放队列条目：阅读页内连续播放使用
class _PlaylistEntry {
  final String bookId;
  final String title;
  final String filePath;
  final BookFormat format;

  const _PlaylistEntry({
    required this.bookId,
    required this.title,
    required this.filePath,
    required this.format,
  });
}

class _ReaderPageState extends ConsumerState<ReaderPage> {
  final ScrollController _scrollController = ScrollController();
  PageController _pageController = PageController(keepPage: false);
  final GlobalKey _scrollSliverKey = GlobalKey();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  bool _showControls = false;
  bool _isLoading = true;
  bool _isOcrProcessing = false;  // OCR 识别进度（独立于 _isLoading，避免销毁 PageView）
  String? _errorMessage;

  ReaderBook? _readerBook;
  BookUiModel? _currentBook;

  /// 当前 TXT 书籍使用的编码（仅 TXT 格式有意义）
  TxtEncoding _txtEncoding = TxtEncoding.auto;

  int _currentPage = 1;
  double _currentProgress = 0.0;
  String? _currentChapter;

  ReaderTocItem? _activeTocItem;
  int _visibleParagraph = 0;
  List<ReaderParagraph> _paragraphs = const [];
  List<int> _chapterStarts = const [];
  bool _hasBookmark = false;

  Timer? _progressSaveTimer;
  Timer? _autoScrollTimer;

  /// 标记是否已根据 _currentProgress 进行过初始页面定位（防止 rebuild 时反复 jumpToPage）
  bool _hasInitialPositioned = false;

  /// 双指缩放开始时的基准 zoomLevel（避免缩放过程跳跃）
  double _baseZoomLevel = 1.0;

  /// 当前按在阅读内容上的手指位置（指针 id -> 全局坐标）。
  ///
  /// 双指缩放不走 GestureDetector 的手势竞技场：PageView/ScrollView 的水平/垂直
  /// 拖动识别器会先抢走第一根手指，导致缩放手势只能拿到一根手指而失效。
  /// 这里用 Listener 直接统计每根手指并手算缩放，彻底绕开竞技场。
  final Map<int, Offset> _readerPointers = {};

  /// 双指按下时的初始两指间距；>0 表示正在缩放。
  double _pinchStartDistance = 0;

  /// 多指手势进行中：保持翻页/滚动禁用，直到所有手指抬起。
  bool _pinchActive = false;

  /// 缩放过程中节流应用，避免每帧重排整页文字。
  DateTime _lastZoomApplied = DateTime.fromMillisecondsSinceEpoch(0);
  double _pendingZoom = 1.0;
  bool _scaleUpdated = false;

  /// 播放队列（从播放列表打开时），用于上一首/下一首与自动连播
  List<_PlaylistEntry> _playlistEntries = const [];
  int _playlistIndex = -1;

  /// 防止音频结束与 TTS 结束重复触发跨书跳转
  bool _switchingPlaylistItem = false;

  /// 自动播放只启动一次
  bool _autoplayStarted = false;

  /// ReaderPage 代次：新阅读页接管全局 TTS 后，旧页 dispose 不再清回调/停止朗读。
  static int _readerGeneration = 0;
  late int _generation;

  /// OCR 单页识别结果缓存：页码 -> 章节内容
  final Map<int, ReaderChapter> _ocrPageCache = {};
  /// 当前 OCR 缓存对应的去水印配置；配置变化时缓存失效。
  bool? _ocrCacheWatermark;

  /// PDF 页面平移/缩放矩阵缓存：页码 -> Matrix4
  final Map<int, Matrix4> _pageTransformCache = {};
  _OcrEngineAdapter? _ocrEngineAdapter;

  /// 离线 TTS 朗读服务
  TtsService? _ttsService;

  /// 阅读会话追踪
  AppDatabase? _readerDb;
  Future<String?>? _sessionStart;
  Future<void> _progressWrites = Future.value();
  final Set<int> _sessionPages = {};
  final DateTime _openedAt = DateTime.now();
  bool _closed = false;

  bool get _isFixedPage => _readerBook?.mode == ReaderMode.original;

  int _paragraphsPerPage(ReaderSettings settings) =>
      (240 / settings.effectiveFontSize).clamp(3, 50).toInt();

  int _pageCount(ReaderSettings settings) {
    if (_isFixedPage) return _readerBook!.totalPages;
    return (_paragraphs.length / _paragraphsPerPage(settings)).ceil();
  }
  /// 当前书籍是否为文本格式（可应用字号/缩放控件）
  bool get _isTextFormat {
    final book = _readerBook;
    if (book == null) return true;
    // OCR 重排后变为文本模式
    if (book.mode == ReaderMode.ocrReflow) return true;
    if (book.format == BookFormat.comic) return false;
    return book.format == BookFormat.txt ||
        book.format == BookFormat.epub ||
        book.format == BookFormat.docx ||
        book.format == BookFormat.fb2 ||
        book.format == BookFormat.mobi ||
        book.format == BookFormat.azw3 ||
        _supportsEncodingSwitch();
  }

  /// 当前页是否已有 OCR 缓存（PDF/图片单页识别后）
  bool get _currentPageHasOcrCache {
    final book = _readerBook;
    if (book == null) return false;
    if (book.format != BookFormat.pdf && book.format != BookFormat.image) return false;
    return _ocrPageCache.containsKey(_currentPage);
  }

  @override
  void initState() {
    super.initState();
    _generation = ++_readerGeneration;
    _loadBookContent();
    _scrollController.addListener(_onScroll);
    _ttsService = ref.read(ttsServiceProvider);
    final ttsSettings = ref.read(readerSettingsProvider);
    _ttsService!.applyPreferences(
      engine: ttsSettings.ttsEngine,
      voiceName: ttsSettings.ttsVoiceName,
      voiceLocale: ttsSettings.ttsVoiceLocale,
      rate: ttsSettings.ttsSpeechRate,
    );
    _ttsService!.onStateChanged = (state) {
      if (!mounted) return;
      setState(() {});
      final error = _ttsService?.lastError;
      if (state == TtsState.stopped && error != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(error),
          duration: const Duration(seconds: 5),
        ));
      }
    };
    _ttsService!.onPageComplete = () {
      unawaited(_continueTtsOnNextPage());
    };
  }

  @override
  void dispose() {
    _closed = true;
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _pageController.dispose();
    _progressSaveTimer?.cancel();
    _saveProgress();
    _autoScrollTimer?.cancel();
    // 服务由 ttsServiceProvider 持有，阅读器退出时只解除回调并停止朗读。
    // 若已有更新的阅读页接管（播放列表跨书连播），旧页不能停止全局 TTS。
    final ttsService = _ttsService;
    if (ttsService != null && _generation == _readerGeneration) {
      ttsService.onStateChanged = null;
      ttsService.onPageComplete = null;
      ttsService.onParagraphChanged = null;
      unawaited(ttsService.stop());
    }
    _ocrEngineAdapter?.close();
    _endReadingSession();
    super.dispose();
  }

  Future<String?> _startReadingSession(AppDatabase db, String bookId) async {
    try {
      final id = await db.insertReadingSession(
        bookId: bookId,
        startedAt: _openedAt,
        startPage: _currentPage,
      );
      // Do not lose the inserted session ID if updating the count fails.
      unawaited(db.incrementReadCount(bookId).catchError((Object e) {
        debugPrint('Reader count update failed: $e');
      }));
      return id;
    } catch (e) {
      debugPrint('Reader session start failed: $e');
      return null;
    }
  }

  Future<void> _endReadingSession() async {
    final db = _readerDb;
    final session = _sessionStart;
    if (db == null || session == null) return;
    final pagesRead = _sessionPages.length;
    final endPage = _currentPage;
    try {
      final id = await session;
      if (id == null) return;
      await db.transaction(() async {
        await db.endReadingSession(id, pagesRead: pagesRead, endPage: endPage);
        await db.finalizeReadingSession(id);
      });
    } catch (e) {
      debugPrint('Reader session end failed: $e');
    }
  }
  List<String> _currentPageParagraphs() {
    final readerBook = _readerBook;
    if (readerBook == null) return const [];
    if (_isFixedPage && _currentPageHasOcrCache) {
      return _ocrPageCache[_currentPage]?.paragraphs
              .map((paragraph) => paragraph.text)
              .where((text) => text.trim().isNotEmpty)
              .toList() ??
          const [];
    }
    final allParagraphs = readerBook.allParagraphs;
    final paragraphsPerPage = _paragraphsPerPage(ref.read(readerSettingsProvider));
    final start = ((_currentPage - 1) * paragraphsPerPage)
        .clamp(0, allParagraphs.length);
    final end = (start + paragraphsPerPage).clamp(0, allParagraphs.length);
    return allParagraphs
        .sublist(start, end)
        .map((paragraph) => paragraph.text)
        .where((text) => text.trim().isNotEmpty)
        .toList();
  }

  int _ttsPageRun = 0;

  Future<void> _continueTtsOnNextPage() async {
    if (!mounted || _closed) return;
    final run = ++_ttsPageRun;
    final settings = ref.read(readerSettingsProvider);
    if (settings.pageMode == PageMode.scroll) {
      if (!_scrollController.hasClients) return;
      final position = _scrollController.position;
      if (position.pixels >= position.maxScrollExtent - 1) {
        await _advancePlaylistIfPossible();
        return;
      }
      await _nextPageForTts();
    } else {
      if (!_pageController.hasClients || _currentPage >= _pageCount(settings)) {
        await _advancePlaylistIfPossible();
        return;
      }
      await _nextPageForTts();
    }
    // 等翻页/滚动后的页码更新，再读取新页内容。
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted || _closed || _ttsService == null || run != _ttsPageRun) return;
    final paragraphs = _currentPageParagraphs();
    if (paragraphs.isEmpty) {
      // 空页不会触发 onPageComplete，直接尝试推进，避免连播卡住。
      await _advancePlaylistIfPossible();
      return;
    }
    _ttsService!.setContent(paragraphs);
    await _ttsService!.speak();
  }

  /// 播放列表连播：跳转到下一项；没有下一项时提示结束。
  Future<void> _advancePlaylistIfPossible() async {
    if (!mounted || _closed || _switchingPlaylistItem) return;
    if (_playlistEntries.isEmpty) return;
    final next = _playlistIndex + 1;
    if (next >= _playlistEntries.length) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('播放列表已结束')),
        );
      }
      return;
    }
    _openPlaylistEntry(next);
  }

  /// 用 pushReplacement 打开队列中的指定项，返回键直接回播放列表页。
  void _openPlaylistEntry(int index) {
    if (!mounted || _switchingPlaylistItem) return;
    if (index < 0 || index >= _playlistEntries.length) return;
    final playlistId = widget.playlistId;
    if (playlistId == null) return;
    _switchingPlaylistItem = true;
    final entry = _playlistEntries[index];
    context.pushReplacement(
      '/reader/${entry.bookId}?playlistId=$playlistId&autoplay=1',
    );
  }

  /// 保存音频播放位置（仅在暂停、退出、完成等低频时机调用）。
  void _saveAudioPosition(Duration position) {
    final book = _currentBook;
    final db = _readerDb;
    if (book == null || db == null) return;
    final ms = position.inMilliseconds;
    if (ms < 0) return;
    unawaited(db.updateAudioPosition(book.id, ms));
  }

  /// 切换 TTS 朗读状态：播放/停止
  Future<void> _toggleTts() async {
    final service = _ttsService;
    if (service == null || _readerBook == null) return;
    _ttsPageRun++;

    if (service.isPlaying) {
      await service.stop();
      return;
    }

    service.setContent(_currentPageParagraphs());
    // 启动失败原因由 onStateChanged 统一展示，避免重复 SnackBar。
    await service.speak();
  }

  /// TTS 朗读完当前页后自动翻到下一页
  Future<void> _nextPageForTts() async {
    final settings = ref.read(readerSettingsProvider);
    if (settings.pageMode == PageMode.scroll) {
      // 滚动模式：用 ScrollController 滚动
      if (_scrollController.hasClients) {
        final maxScroll = _scrollController.position.maxScrollExtent;
        final viewportHeight = _scrollController.position.viewportDimension;
        final targetScroll =
            (_scrollController.position.pixels + viewportHeight * 0.8)
                .clamp(0.0, maxScroll);
        await _scrollController.animateTo(
          targetScroll,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      }
    } else {
      // 翻页模式：用 PageController
      if (_pageController.hasClients) {
        await _pageController.nextPage(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      }
    }
  }

  /// 根据当前 settings 启停自动滚屏定时器
  void _syncAutoScroll(ReaderSettings settings) {
    if (!settings.enableAutoScroll || !_scrollController.hasClients) {
      _autoScrollTimer?.cancel();
      _autoScrollTimer = null;
      return;
    }
    // 已经在跑：更新速度
    if (_autoScrollTimer != null) {
      _autoScrollTimer?.cancel();
    }
    // 速度：autoScrollSpeed 是像素/秒，转换为定时器间隔
    final speed = settings.autoScrollSpeed.clamp(10.0, 200.0);
    const stepPx = 1.0; // 每次滚动 1 像素
    final intervalMs = ((1000.0 / speed) * stepPx).clamp(8, 200).toInt();
    _autoScrollTimer = Timer.periodic(
      Duration(milliseconds: intervalMs),
      (_) {
        if (!_scrollController.hasClients) return;
        final pos = _scrollController.position;
        if (pos.pixels >= pos.maxScrollExtent) {
          // 已到末尾，停止
          _autoScrollTimer?.cancel();
          _autoScrollTimer = null;
          return;
        }
        _scrollController.jumpTo(
          (pos.pixels + stepPx).clamp(0.0, pos.maxScrollExtent),
        );
      },
    );
  }

  Future<void> _loadBookContent() async {
    try {
      final db = await ref.read(dbProvider.future);
      if (!mounted) return;
      final row = await db.getBookById(widget.bookId);
      if (!mounted) return;
      if (row == null) throw StateError('找不到这本书');
      final book = BookUiModel.fromTable(row);
      _readerDb = db;
      _currentBook = book;

      // 播放列表上下文：一次性取完整队列，用于连续播放
      await _loadPlaylistQueue(db, book);

      // 系统缓存需重新向原始 URI 校验；不覆盖独立导入的本地副本。
      var readPath = book.filePath;
      final isSafCache = p.split(readPath).contains('saf_cache');
      final sourceUri = readPath.startsWith('content://')
          ? readPath
          : book.fileUri;
      if (sourceUri != null && sourceUri.startsWith('content://') &&
          (readPath == sourceUri || isSafCache || !await File(readPath).exists())) {
        final local = await PlatformPath.toLocalPath(sourceUri, strict: true);
        if (!mounted) return;
        if (local.startsWith('content://')) {
          throw StateError('无法访问原始文件（SAF 缓存失败）');
        }
        if (local != book.filePath) await db.updateBookFilePath(book.id, local);
        if (!mounted) return;
        readPath = local;
      }
      if (readPath.isEmpty || !File(readPath).existsSync()) {
        setState(() {
          _isLoading = false;
          if (book.fileUri == null) {
            _errorMessage = '文件不存在且无原始URI可恢复\n'
                '路径: ${book.filePath}\n\n'
                '此书可能是旧版本导入的，请删除后重新导入。';
          } else {
            _errorMessage = '文件不存在: ${book.filePath}\n\n'
                '尝试通过原始URI恢复失败，请重新导入。';
          }
        });
        return;
      }

      // 根据格式选择解析引擎
      ReaderBook? readerBook;
      switch (book.format) {
        case BookFormat.epub:
          readerBook = await epub_engine.EpubReader.parse(
            readPath,
            bookId: book.id,
          );
        case BookFormat.pdf:
          readerBook = await pdf_engine.PdfTextExtractor.parse(
            readPath,
            bookId: book.id,
          );
        case BookFormat.txt:
          // 读取用户保存的编码偏好；首次打开为 auto
          final saved = TxtEncoding.fromDbValue(book.txtEncoding);
          _txtEncoding = saved;
          readerBook = await txt_engine.TxtReader.parse(
            readPath,
            bookId: book.id,
            encoding: saved,
          );
        case BookFormat.docx:
          // 同时支持 .docx 和旧版 .doc（OLE 格式尽力解析）
          readerBook = await docx_engine.DocxReader.parse(
            readPath,
            bookId: book.id,
          );
        case BookFormat.image:
          readerBook = ReaderBook(
            bookId: book.id,
            title: book.title,
            author: book.author,
            format: BookFormat.image,
            chapters: [],
            toc: [],
            totalPages: 1,
            mode: ReaderMode.original,
            filePath: readPath,
          );
        case BookFormat.audio:
          readerBook = ReaderBook(
            bookId: book.id,
            title: book.title,
            author: book.author,
            format: BookFormat.audio,
            chapters: [],
            toc: [],
            totalPages: 0,
            mode: ReaderMode.original,
            filePath: readPath,
          );
        case BookFormat.markdown:
        case BookFormat.html:
          // 以纯文本查看这两种基于文本的格式。
          final saved = TxtEncoding.fromDbValue(book.txtEncoding);
          _txtEncoding = saved;
          readerBook = await txt_engine.TxtReader.parse(
            readPath,
            bookId: book.id,
            encoding: saved,
          );
        case BookFormat.djvu:
          throw const ReaderFormatException(
            '暂不支持 DJVU 格式，请先转换为 PDF 后再导入阅读。',
          );
        case BookFormat.fb2:
          readerBook = await fb2_engine.Fb2Reader.parse(
            readPath,
            bookId: book.id,
          );
        case BookFormat.comic:
          readerBook = await comic_engine.ComicReader.parse(
            readPath,
            bookId: book.id,
            title: book.title,
            author: book.author,
          );
        case BookFormat.mobi:
        case BookFormat.azw3:
          readerBook = await kindle_engine.KindleReader.parse(
            readPath,
            bookId: book.id,
            format: book.format,
          );
        default:
          throw UnsupportedError('暂不支持 ${book.format.name} 格式的阅读');
      }

      if (!mounted) return;

      final rawPosition = GoRouterState.of(context).uri.queryParameters['position'];
      final linkPosition = double.tryParse(rawPosition ?? '');
      final fromLink = linkPosition != null && linkPosition.isFinite;
      final progress = fromLink ? linkPosition : book.readingProgress;
      final settings = ref.read(readerSettingsProvider);

      _setReaderBook(readerBook);
      _currentProgress = progress.isFinite ? progress.clamp(0.0, 1.0) : 0.0;
      _visibleParagraph = restoreParagraph(_currentProgress, _paragraphs.length);
      _currentPage = _isFixedPage
          ? restoreFixedPage(
              pageCount: readerBook.totalPages,
              progress: _currentProgress,
              savedPage: fromLink ? 0 : book.currentPage,
            )
          : _visibleParagraph ~/ _paragraphsPerPage(settings) + 1;
      if (_isFixedPage && readerBook.totalPages > 0) {
        _currentProgress = _currentPage / readerBook.totalPages;
      }
      _pageController.dispose();
      _pageController = PageController(initialPage: _currentPage - 1, keepPage: false);
      _hasInitialPositioned = _isFixedPage || settings.pageMode != PageMode.scroll;
      _updateCurrentChapter();
      setState(() => _isLoading = false);

      if ((readerBook.chapters.isNotEmpty ||
          book.format == BookFormat.image ||
          book.format == BookFormat.audio ||
          book.format == BookFormat.comic)) {
        _sessionStart = _startReadingSession(db, book.id);
      }
      if (settings.autoOcrCurrentPage && _supportsOcrReflow()) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _onOcrCurrentPageReflow(automatic: true);
        });
      }
      // 从播放列表打开：文本书自动开始 TTS 朗读（音频由播放器自行 autoPlay）
      if (widget.autoplay && !_autoplayStarted && _isTextFormat) {
        _autoplayStarted = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _closed) return;
          final service = _ttsService;
          if (service == null || service.isPlaying) return;
          final paragraphs = _currentPageParagraphs();
          if (paragraphs.isEmpty) return;
          service.setContent(paragraphs);
          unawaited(service.speak());
        });
      }
    } on ReaderFormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.message;
      });
    } catch (e, st) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = '加载失败: $e';
      });
      debugPrint('ReaderPage load error: $e\n$st');
    }
  }

  /// 读取播放列表队列；当前书不在列表中时忽略队列（按普通单书模式处理）。
  Future<void> _loadPlaylistQueue(AppDatabase db, BookUiModel book) async {
    final playlistId = widget.playlistId;
    if (playlistId == null) return;
    try {
      final books = await db.getPlaylistBooks(playlistId);
      final entries = [
        for (final item in books)
          _PlaylistEntry(
            bookId: item.id,
            title: item.title,
            filePath: item.filePath,
            format: BookFormat.fromValue(item.format.value),
          ),
      ];
      final index = entries.indexWhere((entry) => entry.bookId == book.id);
      if (index < 0) return;
      _playlistEntries = entries;
      _playlistIndex = index;
    } catch (e) {
      debugPrint('读取播放列表失败: $e');
    }
  }

  void _setReaderBook(ReaderBook? book) {
    _readerBook = book;
    _paragraphs = _isFixedPage ? const [] : book?.allParagraphs ?? const [];
    int start = 0;
    _chapterStarts = [];
    for (final chapter in book?.chapters ?? const <ReaderChapter>[]) {
      _chapterStarts.add(start);
      start += chapter.paragraphs.length + 1;
    }
  }

  void _updateCurrentChapter() {
    final book = _readerBook;
    if (book == null) return;
    ReaderTocItem? active;
    int activeStart = -1;
    for (final item in book.toc) {
      final index = item.chapterIndex;
      if (!_isFixedPage && (index < 0 || index >= _chapterStarts.length)) continue;
      final start = _isFixedPage ? item.pageNumber : _chapterStarts[index];
      if (start <= (_isFixedPage ? _currentPage : _visibleParagraph) &&
          start >= activeStart) {
        active = item;
        activeStart = start;
      }
    }
    _activeTocItem = active;
    _currentChapter = active?.title;
  }

  int? _firstVisibleParagraph() {
    final sliver = _scrollSliverKey.currentContext?.findRenderObject();
    if (sliver is! RenderSliverMultiBoxAdaptor || sliver.geometry == null) return null;
    final offset = sliver.constraints.scrollOffset;
    var child = sliver.firstChild;
    while (child != null) {
      // 仅使用公开 API：以子节点起点与下一个子节点起点界定可见区间。
      final next = sliver.childAfter(child);
      final end = next == null
          ? double.infinity
          : (sliver.childScrollOffset(next) ?? double.infinity);
      if (offset < end) return sliver.indexOf(child);
      child = next;
    }
    return null;
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _closed) return;
    final position = _scrollController.position;
    if (!position.hasContentDimensions) return;
    final extent = position.maxScrollExtent;
    final progress = extent > 0 ? (position.pixels / extent).clamp(0.0, 1.0) : 0.0;
    setState(() => _currentProgress = progress);
    // During a scroll callback the sliver still describes the previous frame.
    if (_scrollPositionPending) return;
    _scrollPositionPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollPositionPending = false;
      if (!mounted || _closed || !_scrollController.hasClients) return;
      final first = _firstVisibleParagraph();
      if (first != null && first != _visibleParagraph) {
        setState(() {
          _visibleParagraph = first;
          _currentPage = first ~/ _paragraphsPerPage(ref.read(readerSettingsProvider)) + 1;
          _sessionPages.add(_currentPage);
          _updateCurrentChapter();
        });
      }
      _debounceSaveProgress();
    });
  }

  bool _scrollPositionPending = false;
  void _debounceSaveProgress() {
    _progressSaveTimer?.cancel();
    _progressSaveTimer = Timer(const Duration(seconds: 2), _saveProgress);
  }

  /// PDF/图片格式：上一页（放大状态下边缘点击触发）
  void _pdfPrevPage() {
    if (_pageController.hasClients && _currentPage > 1) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  /// PDF/图片格式：下一页（放大状态下边缘点击触发）
  void _pdfNextPage() {
    if (_pageController.hasClients && _currentPage < _readerBook!.totalPages) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _saveProgress() {
    final book = _currentBook;
    final db = _readerDb;
    // A quick exit or a failed load must not overwrite the saved position.
    if (book == null || db == null || _sessionStart == null) return _progressWrites;
    final page = _currentPage;
    final progress = _currentProgress;
    _progressWrites = _progressWrites.then((_) async {
      try {
        await db.updateBookProgress(book.id, page, progress);
      } catch (e) {
        debugPrint('Reader progress save failed: $e');
      }
    });
    return _progressWrites;
  }
  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(readerSettingsProvider);

    ref.listen(readerSettingsProvider.select((s) => (s.effectiveFontSize, s.pageMode)), (prev, next) {
      if (prev != null && prev != next && !_isFixedPage) {
        _hasInitialPositioned = false;
        _currentProgress = paragraphProgress(_visibleParagraph, _paragraphs.length);
      }
    });
    // 自动滚屏状态同步（仅在文本格式且滚屏模式下有意义）
    if (_isTextFormat) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncAutoScroll(settings);
      });
    } else {
      _autoScrollTimer?.cancel();
      _autoScrollTimer = null;
    }

    if (_isLoading) {
      return Scaffold(
        backgroundColor: _backgroundColor(settings.readerTheme),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        backgroundColor: _backgroundColor(settings.readerTheme),
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, size: 64, color: Colors.grey[400]),
                const SizedBox(height: 16),
                Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey[600]),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    setState(() {
                      _isLoading = true;
                      _errorMessage = null;
                    });
                    _loadBookContent();
                  },
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_readerBook == null ||
        (_readerBook!.chapters.isEmpty &&
            _readerBook!.format != BookFormat.image &&
            _readerBook!.format != BookFormat.audio &&
            _readerBook!.format != BookFormat.comic)) {
      return Scaffold(
        backgroundColor: _backgroundColor(settings.readerTheme),
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        body: Center(
          child: Text('无法解析此文件', style: TextStyle(color: Colors.grey[600])),
        ),
      );
    }

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) return;
        // 关闭阅读器：进度已在 dispose() 中保存
        // 正常 pop 会通过 GoRouter 返回到上一级页面
      },
      child: Scaffold(
      key: _scaffoldKey,
      backgroundColor: _backgroundColor(settings.readerTheme),
      drawer: _readerBook!.toc.isNotEmpty
          ? TocDrawer(
              chapters: _readerBook!.toc
                  .map((item) => TocItem(
                        id: item.id,
                        title: item.title,
                        pageNumber: item.pageNumber,
                      ))
                  .toList(),
              currentChapterId: _activeTocItem?.id,
              onChapterSelected: (item) {
                Navigator.of(context).pop();
                _scrollToChapter(_readerBook!.toc.firstWhere((entry) => entry.id == item.id));
              },
            )
          : null,
      body: Stack(
        children: [
          // 内容：始终占满全屏，控制栏显示时通过 Padding 让出可视区域
          // 保持 InteractiveViewer 视口不变，平移/缩放位置稳定
          Padding(
            padding: EdgeInsets.only(
              top: _showControls ? 56 + MediaQuery.of(context).padding.top : 0,
              bottom: _showControls ? 52 + MediaQuery.of(context).padding.bottom : 0,
            ),
            child: _buildReaderContent(context, settings),
          ),
          if (_isOcrProcessing)
            Positioned.fill(
              child: Container(
                color: Colors.black38,
                child: const Center(child: CircularProgressIndicator()),
              ),
            ),
          if (_showControls)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: ReaderControls(
                position: ReaderControlsPosition.top,
                onBack: () => context.pop(),
                onToc: () {
                  if (_readerBook!.toc.isNotEmpty) {
                    _scaffoldKey.currentState?.openDrawer();
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('本书无目录')),
                    );
                  }
                },
                onSearch: _onSearchTap,
                onBookmark: _onBookmarkTap,
                onOcrReflow: _supportsOcrReflow() ? _onOcrCurrentPageReflow : null,
                onEncoding: _supportsEncodingSwitch() ? _onEncodingTap : null,
                onTtsToggle: _isTextFormat || _currentPageHasOcrCache ? _toggleTts : null,
                isTtsPlaying: _ttsService?.isPlaying ?? false,
                onMenuSelected: _onMenuSelected,
                hasBookmark: _hasBookmark,
                progress: _currentProgress,
                chapterTitle: _currentChapter,
                currentPage: _currentPage,
                totalPages: _pageCount(settings),
              ),
            ),
          if (_showControls)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ReaderControls(
                position: ReaderControlsPosition.bottom,
                showTextControls: _isTextFormat || _currentPageHasOcrCache,
                onBack: () => context.pop(),
                onToc: () => _scaffoldKey.currentState?.openDrawer(),
                onSearch: _onSearchTap,
                onBookmark: _onBookmarkTap,
                onOcrReflow: _supportsOcrReflow() ? _onOcrCurrentPageReflow : null,
                onEncoding: _supportsEncodingSwitch() ? _onEncodingTap : null,
                onMenuSelected: _onMenuSelected,
                hasBookmark: _hasBookmark,
                progress: _currentProgress,
                chapterTitle: _currentChapter,
                currentPage: _currentPage,
                totalPages: _pageCount(settings),
                onSmartCenter: () {
                  ref.read(readerSettingsProvider.notifier).toggleSmartCenter();
                },
                smartCenterEnabled: settings.smartCenter,
                onPageZoomIn: () {
                  ref.read(readerSettingsProvider.notifier)
                      .setPageZoomLevel((settings.pageZoomLevel + 0.2).clamp(0.5, 5.0));
                },
                onPageZoomOut: () {
                  ref.read(readerSettingsProvider.notifier)
                      .setPageZoomLevel((settings.pageZoomLevel - 0.2).clamp(0.5, 5.0));
                },
                onPageZoomReset: () {
                  ref.read(readerSettingsProvider.notifier).setPageZoomLevel(1.0);
                },
                pageZoomScale: settings.pageZoomLevel,
              ),
            ),
          // 朗读语速快捷调节：不占用工具栏宽度，窄屏也不会挤压顶部图标
          if ((_showControls || (_ttsService?.isPlaying ?? false)) &&
              (_isTextFormat || _currentPageHasOcrCache))
            Positioned(
              right: 16,
              bottom: (_showControls
                      ? 52 + MediaQuery.of(context).padding.bottom
                      : MediaQuery.of(context).padding.bottom) +
                  12,
              child: const TtsRateControl(),
            ),
        ],
      ),
    ),
      );
  }

  /// 智能居中：根据字号计算最佳文本区域宽度并返回对称的左右边距
  (double, double) _computeOptimalMargins(double screenWidth, double fontSize) {
    if (!ref.read(readerSettingsProvider).smartCenter) {
      final s = ref.read(readerSettingsProvider);
      return (s.marginLeft, s.marginRight);
    }
    const optimalCharCount = 35.0;
    final optimalWidth = fontSize * optimalCharCount;
    final sideMargin = ((screenWidth - optimalWidth) / 2).clamp(0.0, screenWidth / 4);
    return (sideMargin, sideMargin);
  }

  Widget _buildReaderContent(BuildContext context, ReaderSettings settings) {
    // 图片格式使用图片查看器
    if (_readerBook!.format == BookFormat.image) {
      return _buildImageViewer(context, settings);
    }
    // 音频格式使用音频播放器
    if (_readerBook!.format == BookFormat.audio) {
      return _buildAudioPlayer(context, settings);
    }
    // PDF 使用原版图片渲染模式
    if (_readerBook!.format == BookFormat.pdf && _readerBook!.mode == ReaderMode.original) {
      return _buildPdfImageReader(context, settings);
    }
    // 漫画：按页图片序列
    if (_readerBook!.format == BookFormat.comic) {
      return _buildComicReader(context, settings);
    }
    switch (settings.pageMode) {
      case PageMode.scroll:
        return _buildScrollReader(context, settings);
      case PageMode.slide:
      case PageMode.simulation:
        return _buildPageReader(context, settings);
    }
  }

  /// PDF 图片渲染模式
  Widget _buildPdfImageReader(BuildContext context, ReaderSettings settings) {
    return _ToggleHolder(
      onToggle: () {
        if (mounted) setState(() => _showControls = !_showControls);
      },
      child: Listener(
        onPointerDown: _onReaderPointerDown,
        onPointerMove: _onReaderPointerMove,
        onPointerUp: _onReaderPointerUp,
        onPointerCancel: _onReaderPointerUp,
        child: PageView.builder(
          controller: _pageController,
          itemCount: _readerBook!.totalPages,
          physics: _pinchActive ? const NeverScrollableScrollPhysics() : null,
        onPageChanged: (page) {
          setState(() {
            _currentPage = page + 1;
            _currentProgress = _currentPage / _readerBook!.totalPages;
            _sessionPages.add(_currentPage);
            _updateCurrentChapter();
          });
          _debounceSaveProgress();
          // 自动 OCR 当前页（若开启且无缓存）
          if (settings.autoOcrCurrentPage && !_ocrPageCache.containsKey(_currentPage)) {
            _onOcrCurrentPageReflow();
          }
        },
        itemBuilder: (context, index) {
          final pageNum = index + 1;
          // 优先使用 OCR 识别结果
          if (_ocrPageCache.containsKey(pageNum)) {
            final chapter = _ocrPageCache[pageNum]!;
            return _buildOcrPageView(context, settings, chapter);
          }
          return _PdfPageView(
            filePath: _readerBook!.filePath!,
            pageNumber: pageNum,
            backgroundColor: _backgroundColor(settings.readerTheme),
            zoomScale: settings.pageZoomLevel,
            initialTransform: _pageTransformCache[pageNum],
            onZoomChanged: (scale) {
              ref.read(readerSettingsProvider.notifier).setPageZoomLevel(scale);
            },
            onTransformChanged: (matrix) {
              _pageTransformCache[pageNum] = matrix;
            },
            onPrevPage: _pdfPrevPage,
            onNextPage: _pdfNextPage,
          );
        },
        ),
      ),
    );
  }

  /// 漫画：按页图片序列，复用 _PdfPageView 的缩放/平移/双击/边缘翻页。
  Widget _buildComicReader(BuildContext context, ReaderSettings settings) {
    final pages = _readerBook!.pageImagePaths ?? const <String>[];
    final cacheWidth =
        (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context))
            .round();
    return _ToggleHolder(
      onToggle: () {
        if (mounted) setState(() => _showControls = !_showControls);
      },
      child: Listener(
        onPointerDown: _onReaderPointerDown,
        onPointerMove: _onReaderPointerMove,
        onPointerUp: _onReaderPointerUp,
        onPointerCancel: _onReaderPointerUp,
        child: PageView.builder(
          controller: _pageController,
          itemCount: pages.length,
          physics: _pinchActive ? const NeverScrollableScrollPhysics() : null,
          onPageChanged: (page) {
            setState(() {
              _currentPage = page + 1;
              _currentProgress = pages.isEmpty ? 0 : _currentPage / pages.length;
              _sessionPages.add(_currentPage);
              _updateCurrentChapter();
            });
            _debounceSaveProgress();
          },
          itemBuilder: (context, index) {
            final pageNum = index + 1;
            return _PdfPageView(
              backgroundColor: _backgroundColor(settings.readerTheme),
              zoomScale: settings.pageZoomLevel,
              initialTransform: _pageTransformCache[pageNum],
              onZoomChanged: (scale) {
                ref.read(readerSettingsProvider.notifier).setPageZoomLevel(scale);
              },
              onTransformChanged: (matrix) {
                _pageTransformCache[pageNum] = matrix;
              },
              onPrevPage: _pdfPrevPage,
              onNextPage: _pdfNextPage,
              pageContentBuilder: (context) => Image.file(
                File(pages[index]),
                fit: BoxFit.contain,
                gaplessPlayback: true,
                cacheWidth: cacheWidth,
                errorBuilder: (_, __, ___) => const Center(
                  child: Icon(Icons.broken_image, size: 64, color: Colors.grey),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// OCR 文本页面：用 PdfPageView 包裹，支持双指缩放 + 单指拖动 + 双击缩放
  Widget _buildOcrPageView(
    BuildContext context,
    ReaderSettings settings,
    ReaderChapter chapter,
  ) {
    return _PdfPageView(
      zoomScale: settings.pageZoomLevel,
      backgroundColor: _backgroundColor(settings.readerTheme),
      onZoomChanged: (scale) {
        ref.read(readerSettingsProvider.notifier).setPageZoomLevel(scale);
      },
      onPrevPage: _currentPage > 1 ? _pdfPrevPage : null,
      onNextPage: _currentPage < _readerBook!.totalPages ? _pdfNextPage : null,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () {
          if (mounted) setState(() => _showControls = !_showControls);
        },
        child: Center(
          child: SizedBox(
            width: () {
              final sw = MediaQuery.of(context).size.width;
              final (lm, rm) = _computeOptimalMargins(sw, settings.effectiveFontSize);
              return sw - lm - rm;
            }(),
            child: Container(
              color: _backgroundColor(settings.readerTheme),
              padding: EdgeInsets.only(
                top: settings.marginTop + MediaQuery.of(context).padding.top,
                bottom: settings.marginBottom + MediaQuery.of(context).padding.bottom,
                left: 0,
                right: 0,
              ),
              child: SingleChildScrollView(
                physics: _pinchActive
                    ? const NeverScrollableScrollPhysics()
                    : const BouncingScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: chapter.paragraphs
                      .map((p) => _buildParagraph(context, settings, p))
                      .toList(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildImageViewer(BuildContext context, ReaderSettings settings) {
    // 优先使用 OCR 识别结果（图片格式仅 1 页）
    if (_ocrPageCache.containsKey(1)) {
      final chapter = _ocrPageCache[1]!;
      // 统计手指数，双指按下时禁用 OCR 页内部滚动，避免抢走缩放手势。
      return Listener(
        onPointerDown: _onReaderPointerDown,
        onPointerMove: _onReaderPointerMove,
        onPointerUp: _onReaderPointerUp,
        onPointerCancel: _onReaderPointerUp,
        child: _buildOcrPageView(context, settings, chapter),
      );
    }
    return _ToggleHolder(
      onToggle: () {
        if (mounted) setState(() => _showControls = !_showControls);
      },
      child: _ImageViewerView(
        filePath: _readerBook!.filePath!,
        zoomScale: settings.pageZoomLevel,
        onZoomChanged: (scale) {
          ref.read(readerSettingsProvider.notifier).setPageZoomLevel(scale);
        },
      ),
    );
  }

  Widget _buildAudioPlayer(BuildContext context, ReaderSettings settings) {
    final index = _playlistIndex;
    final hasPlaylist = index >= 0 && _playlistEntries.isNotEmpty;
    return _AudioPlayerView(
      filePath: _readerBook!.filePath!,
      title: _readerBook!.title,
      backgroundColor: _backgroundColor(settings.readerTheme),
      textColor: _textColor(settings.readerTheme),
      onBack: () => Navigator.of(context).pop(),
      initialPositionMs: _currentBook?.audioPositionMs ?? 0,
      autoPlay: widget.autoplay,
      onPrev: hasPlaylist && index > 0
          ? () => _openPlaylistEntry(index - 1)
          : null,
      onNext: hasPlaylist && index + 1 < _playlistEntries.length
          ? () => _openPlaylistEntry(index + 1)
          : null,
      onSavePosition: _saveAudioPosition,
    );
  }

  Widget _buildScrollReader(BuildContext context, ReaderSettings settings) {
    final allParagraphs = _paragraphs;

    // 根据保存的 readingProgress 恢复滚动位置（文本滚动模式）
    if (!_hasInitialPositioned && allParagraphs.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _hasInitialPositioned || !_scrollController.hasClients) return;
        final maxScroll = _scrollController.position.maxScrollExtent;
        if (maxScroll > 0) {
          _scrollController.jumpTo(_currentProgress * maxScroll);
        }
        _hasInitialPositioned = true;
      });
    }

    return Listener(
      onPointerDown: _onReaderPointerDown,
      onPointerMove: _onReaderPointerMove,
      onPointerUp: _onReaderPointerUp,
      onPointerCancel: _onReaderPointerUp,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => setState(() => _showControls = !_showControls),
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: _textWidth(context, settings),
            child: CustomScrollView(
              controller: _scrollController,
              physics: _pinchActive
                  ? const NeverScrollableScrollPhysics()
                  : null,
              slivers: [
                SliverPadding(
                  padding: _textPadding(context, settings),
                  sliver: SliverList.builder(
                    key: _scrollSliverKey,
                    itemCount: allParagraphs.length,
                    itemBuilder: (context, index) =>
                        _buildParagraph(context, settings, allParagraphs[index]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 当前内容是否使用「字号缩放」（EPUB/TXT/DOCX 及 OCR 重排后的文本）。
  /// PDF 原页、图片由 _PdfPageView 内部按「页面缩放」处理，不走这里。
  bool get _usesTextZoom {
    final book = _readerBook;
    if (book == null) return false;
    if (book.format == BookFormat.image ||
        book.format == BookFormat.audio ||
        book.format == BookFormat.comic) {
      return false;
    }
    if (book.format == BookFormat.pdf && book.mode == ReaderMode.original) {
      return false;
    }
    return true;
  }

  void _onReaderPointerDown(PointerDownEvent event) {
    _readerPointers[event.pointer] = event.position;
    if (_readerPointers.length >= 2) {
      if (!_pinchActive) {
        _pinchActive = true;
        setState(() {});
      }
      if (_pinchStartDistance == 0) {
        _pinchStartDistance = _pointerDistance();
        _baseZoomLevel = ref.read(readerSettingsProvider).zoomLevel;
        _pendingZoom = _baseZoomLevel;
        _scaleUpdated = false;
        _lastZoomApplied = DateTime.fromMillisecondsSinceEpoch(0);
      }
    }
  }

  void _onReaderPointerMove(PointerMoveEvent event) {
    if (!_readerPointers.containsKey(event.pointer)) return;
    _readerPointers[event.pointer] = event.position;
    if (!_usesTextZoom) return;
    if (_readerPointers.length < 2 || _pinchStartDistance <= 0) return;
    final distance = _pointerDistance();
    if (!distance.isFinite || distance <= 0) return;
    _pendingZoom =
        (_baseZoomLevel * (distance / _pinchStartDistance)).clamp(0.5, 3.0);
    _scaleUpdated = true;
    // 约 25fps 应用一次，避免每帧整页重排造成卡顿。
    final now = DateTime.now();
    if (now.difference(_lastZoomApplied) < const Duration(milliseconds: 40)) {
      return;
    }
    _lastZoomApplied = now;
    ref.read(readerSettingsProvider.notifier).setZoomLevelLive(_pendingZoom);
  }

  void _onReaderPointerUp(PointerEvent event) {
    _readerPointers.remove(event.pointer);
    // 仍有至少两指，保持缩放状态。
    if (_readerPointers.length >= 2) return;
    if (!_pinchActive) return;
    final applied = _scaleUpdated;
    _pinchActive = false;
    _pinchStartDistance = 0;
    _scaleUpdated = false;
    setState(() {});
    // 手势结束后写入最终值并持久化。
    if (applied && _usesTextZoom) {
      ref.read(readerSettingsProvider.notifier).setZoomLevel(_pendingZoom);
    }
  }

  double _pointerDistance() {
    if (_readerPointers.length < 2) return 0;
    final points = _readerPointers.values.toList(growable: false);
    return (points[0] - points[1]).distance;
  }

  double _textWidth(BuildContext context, ReaderSettings settings) {
    final width = MediaQuery.sizeOf(context).width;
    final (left, right) = _computeOptimalMargins(width, settings.effectiveFontSize);
    return (width - left - right).clamp(0.0, width);
  }

  EdgeInsets _textPadding(BuildContext context, ReaderSettings settings) {
    final padding = MediaQuery.paddingOf(context);
    return EdgeInsets.only(
      top: settings.marginTop + padding.top,
      bottom: settings.marginBottom + padding.bottom,
    );
  }
  Widget _buildPageReader(BuildContext context, ReaderSettings settings) {
    final paragraphsPerPage = _paragraphsPerPage(settings);
    final pageCount = _pageCount(settings);
    if (!_hasInitialPositioned && pageCount > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _hasInitialPositioned || !_pageController.hasClients) return;
        final target = (_visibleParagraph ~/ paragraphsPerPage).clamp(0, pageCount - 1);
        _hasInitialPositioned = true;
        if (_pageController.page?.round() == target) {
          setState(() => _currentPage = target + 1);
        } else {
          _pageController.jumpToPage(target);
        }
      });
    }
    return Listener(
      onPointerDown: _onReaderPointerDown,
      onPointerMove: _onReaderPointerMove,
      onPointerUp: _onReaderPointerUp,
      onPointerCancel: _onReaderPointerUp,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => setState(() => _showControls = !_showControls),
        child: PageView.builder(
          controller: _pageController,
          physics: _pinchActive ? const NeverScrollableScrollPhysics() : null,
          itemCount: pageCount,
          onPageChanged: (page) {
            if (!_hasInitialPositioned) return;
            setState(() {
              _currentPage = page + 1;
              final start = page * paragraphsPerPage;
              final retainsAnchor = _visibleParagraph >= start &&
                  _visibleParagraph < start + paragraphsPerPage;
              if (!retainsAnchor) _visibleParagraph = start;
              _currentProgress =
                  paragraphProgress(_visibleParagraph, _paragraphs.length);
              _sessionPages.add(_currentPage);
              _updateCurrentChapter();
            });
            _debounceSaveProgress();
          },
          itemBuilder: (context, pageIndex) {
            final start = pageIndex * paragraphsPerPage;
            final end =
                (start + paragraphsPerPage).clamp(0, _paragraphs.length);
            return Center(
              child: SizedBox(
                width: _textWidth(context, settings),
                child: ColoredBox(
                  color: _backgroundColor(settings.readerTheme),
                  child: SingleChildScrollView(
                    padding: _textPadding(context, settings),
                    physics: _pinchActive
                        ? const NeverScrollableScrollPhysics()
                        : const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var index = start; index < end; index++)
                          _buildParagraph(
                              context, settings, _paragraphs[index]),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
  Widget _buildParagraph(BuildContext context, ReaderSettings settings, ReaderParagraph paragraph) {
    final textStyle = _paragraphStyle(settings, paragraph.style);

    // 统一使用纯文本渲染（EPUB/TXT/DOCX）：
    // 原 EPUB 章节级 HTML 注入会导致单页内容超长、吞掉 PageView 水平翻页手势，
    // 同时造成章节内容重复渲染（HTML 整章 + 段落列表）。
    return Padding(
      padding: EdgeInsets.only(
        bottom: paragraph.style == ParagraphStyle.heading1
            ? settings.effectiveParagraphSpacing + 8
            : paragraph.style == ParagraphStyle.heading2
                ? settings.effectiveParagraphSpacing + 4
                : settings.effectiveParagraphSpacing,
      ),
      child: SelectableText(
        paragraph.text,
        style: textStyle,
        // SelectableText 内部手势会抢占外层 GestureDetector 的单击；
        // 显式处理单击，保证点在正文文字上也能呼出阅读工具栏。
        onTap: () => setState(() => _showControls = !_showControls),
        contextMenuBuilder: (context, editable) {
          final selection = editable.textEditingValue.selection;
          if (!selection.isValid || selection.isCollapsed) {
            return const SizedBox.shrink();
          }
          final start = selection.start.clamp(0, paragraph.text.length);
          final end = selection.end.clamp(0, paragraph.text.length);
          if (start == end) return const SizedBox.shrink();
          final selected = paragraph.text.substring(start, end);
          final page = _currentPage;
          final chapter = _currentChapter;
          final progress = _currentProgress;
          void dismiss() => editable.hideToolbar();
          return AdaptiveTextSelectionToolbar.buttonItems(
            anchors: editable.contextMenuAnchors,
            buttonItems: [
              ContextMenuButtonItem(
                type: ContextMenuButtonType.copy,
                onPressed: () {
                  dismiss();
                  Clipboard.setData(ClipboardData(text: selected));
                },
              ),
              ContextMenuButtonItem(
                label: '高亮',
                onPressed: () {
                  dismiss();
                  _saveAnnotation(selected, page, chapter, progress);
                },
              ),
              ContextMenuButtonItem(
                label: '颜色',
                onPressed: () async {
                  dismiss();
                  final color = await pickHighlightColor(this.context);
                  if (!mounted || color == null) return;
                  await _saveAnnotation(selected, page, chapter, progress, color: color);
                },
              ),
              ContextMenuButtonItem(
                label: '笔记',
                onPressed: () {
                  dismiss();
                  _onNote(selected, page, chapter, progress);
                },
              ),
              ContextMenuButtonItem(
                label: '搜索',
                onPressed: () {
                  dismiss();
                  _performInBookSearch(selected);
                },
              ),
              ...editable.contextMenuButtonItems.where(
                (item) => item.type == ContextMenuButtonType.selectAll,
              ),
            ],
          );
        },
      ),
    );
  }

  TextStyle _paragraphStyle(ReaderSettings settings, ParagraphStyle style) {
    final baseColor = _textColor(settings.readerTheme);
    final baseFont = settings.effectiveFontSize;
    switch (style) {
      case ParagraphStyle.heading1:
        return TextStyle(
          fontFamily: settings.effectiveFontFamily,
          fontSize: baseFont * 1.5,
          fontWeight: FontWeight.bold,
          height: settings.lineHeight,
          color: baseColor,
        );
      case ParagraphStyle.heading2:
        return TextStyle(
          fontFamily: settings.effectiveFontFamily,
          fontSize: baseFont * 1.3,
          fontWeight: FontWeight.w600,
          height: settings.lineHeight,
          color: baseColor,
        );
      case ParagraphStyle.heading3:
        return TextStyle(
          fontFamily: settings.effectiveFontFamily,
          fontSize: baseFont * 1.15,
          fontWeight: FontWeight.w600,
          height: settings.lineHeight,
          color: baseColor,
        );
      case ParagraphStyle.quote:
        return TextStyle(
          fontFamily: settings.effectiveFontFamily,
          fontSize: baseFont * 0.95,
          fontStyle: FontStyle.italic,
          height: settings.lineHeight,
          color: baseColor.withValues(alpha: 0.7),
        );
      case ParagraphStyle.code:
        return TextStyle(
          fontFamily: 'monospace',
          fontSize: baseFont * 0.9,
          height: settings.lineHeight * 1.2,
          color: baseColor,
        );
      case ParagraphStyle.list:
        return TextStyle(
          fontFamily: settings.effectiveFontFamily,
          fontSize: baseFont,
          height: settings.lineHeight,
          color: baseColor,
        );
      case ParagraphStyle.body:
        return TextStyle(
          fontFamily: settings.effectiveFontFamily,
          fontSize: baseFont,
          height: settings.lineHeight,
          color: baseColor,
        );
    }
  }

  void _scrollToChapter(ReaderTocItem item) {
    if (_isFixedPage) {
      final total = _readerBook!.totalPages;
      if (_pageController.hasClients && total > 0) {
        _pageController.jumpToPage(item.pageNumber.clamp(1, total) - 1);
      }
    } else if (item.chapterIndex >= 0 && item.chapterIndex < _chapterStarts.length) {
      _jumpToParagraph(_chapterStarts[item.chapterIndex]);
    }
  }

  void _jumpToParagraph(int index) {
    if (_paragraphs.isEmpty) return;
    final settings = ref.read(readerSettingsProvider);
    if (settings.pageMode == PageMode.scroll && _scrollController.hasClients) {
      final ratio = paragraphProgress(index, _paragraphs.length);
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent * ratio,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else if (_pageController.hasClients) {
      setState(() {
        _visibleParagraph = index;
        _currentProgress = paragraphProgress(index, _paragraphs.length);
        _updateCurrentChapter();
      });
      _pageController.jumpToPage(index ~/ _paragraphsPerPage(settings));
      _debounceSaveProgress();
    }
  }
  void _onSearchTap() {
    final searchController = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('书内搜索'),
        content: TextField(
          controller: searchController,
          autofocus: true,
          decoration: const InputDecoration(hintText: '输入搜索关键词...'),
          onSubmitted: (value) {
            Navigator.of(dialogContext).pop();
            _performInBookSearch(value);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _performInBookSearch(searchController.text);
            },
            child: const Text('搜索'),
          ),
        ],
      ),
    );
  }

  void _performInBookSearch(String query) {
    if (query.trim().isEmpty || _readerBook == null) return;

    // 在所有段落中搜索
    final results = <_SearchResult>[];
    for (int ci = 0; ci < _readerBook!.chapters.length; ci++) {
      final chapter = _readerBook!.chapters[ci];
      for (int pi = 0; pi < chapter.paragraphs.length; pi++) {
        final text = chapter.paragraphs[pi].text;
        final index = text.toLowerCase().indexOf(query.toLowerCase());
        if (index >= 0) {
          results.add(_SearchResult(
            chapterTitle: chapter.title,
            text: text,
            matchIndex: index,
            queryLength: query.length,
            chapterIndex: ci,
            paragraphIndex: pi,
          ));
        }
      }
    }

    if (!mounted) return;
    if (results.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('未找到匹配内容')),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      builder: (context) => _SearchResultsSheet(
        results: results,
        onResultTap: (result) {
          Navigator.of(context).pop();
          _jumpToSearchResult(result);
        },
      ),
    );
  }

  /// 跳转到搜索结果对应的段落位置（复用 _scrollToChapter 的跳转策略）
  void _jumpToSearchResult(_SearchResult result) {
    final readerBook = _readerBook;
    if (readerBook == null || readerBook.chapters.isEmpty) return;
    if (result.chapterIndex >= readerBook.chapters.length) return;

    if (_isFixedPage) {
      final page = readerBook.chapters[result.chapterIndex].originalPageNumber;
      if (page != null && _pageController.hasClients) {
        _pageController.jumpToPage(page - 1);
      }
    } else {
      _jumpToParagraph(_chapterStarts[result.chapterIndex] + 1 + result.paragraphIndex);
    }
  }
  void _onBookmarkTap() async {
    if (_currentBook == null) return;
    try {
      final db = ref.read(dbProvider).valueOrNull;
      if (db == null) return;
      final bookmark = await db.createBookmark(
        bookId: _currentBook!.id,
        chapterTitle: _currentChapter,
        pageNumber: _currentPage,
        position: _currentProgress,
      );
      if (!mounted) return;
      setState(() => _hasBookmark = true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('书签已添加: 第$_currentPage页'),
            action: SnackBarAction(
              label: '撤销',
              onPressed: () async {
                await db.deleteBookmark(bookmark.id);
                if (mounted) {
                  setState(() => _hasBookmark = false);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('书签已撤销')),
                  );
                }
              },
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('添加书签失败: $e')),
        );
      }
    }
  }

  void _onMenuSelected(String value) {
    switch (value) {
      case 'settings':
        // /reader-settings 是独立可 pop 路由，从阅读器打开后可 pop 回阅读器
        context.push('/reader-settings');
        break;
      case 'bookmarks':
        if (_currentBook != null) {
          context.push('/book/${_currentBook!.id}');
        }
        break;
      case 'highlights':
        if (_currentBook != null) {
          context.push('/book/${_currentBook!.id}');
        }
        break;
    }
  }

  /// 当前文件是否支持 OCR 再排版
  bool _supportsOcrReflow() {
    final book = _readerBook;
    if (book == null) return false;
    return book.format == BookFormat.pdf || book.format == BookFormat.image;
  }

  /// 当前文件是否支持手动切换编码（仅 TXT 系列格式）
  bool _supportsEncodingSwitch() {
    final book = _currentBook;
    if (book == null) return false;
    return book.format == BookFormat.txt ||
        book.format == BookFormat.markdown || book.format == BookFormat.html;
  }

  Future<void> _onEncodingTap() async {
    final book = _currentBook;
    final readerBook = _readerBook;
    if (book == null || readerBook == null) return;
    if (!_supportsEncodingSwitch()) return;

    // 显示编码选择对话框
    final result = await encoding_dialog.showEncodingDialog(
      context,
      filePath: readerBook.filePath ?? book.filePath,
      current: _txtEncoding,
    );
    if (result == null) return;
    if (result == _txtEncoding) return;

    // 切换中显示 loading
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      // 重新解析文件
      final newReaderBook = await txt_engine.TxtReader.parse(
        readerBook.filePath ?? book.filePath,
        bookId: book.id,
        encoding: result,
      );

      if (!mounted) return;
      // 持久化到数据库
      final db = _readerDb;
      if (db != null) {
        try {
          await db.updateBookTxtEncoding(book.id, result.toDbValue());
        } catch (e) {
          debugPrint('保存编码偏好失败: $e');
        }
      }

      // 更新本地状态
      _currentBook = book.copyWith(txtEncoding: result.toDbValue());
      if (!mounted) return;
      setState(() {
        _setReaderBook(newReaderBook);
        _visibleParagraph = 0;
        _txtEncoding = result;
        _isLoading = false;
        _currentPage = 1;
        _currentProgress = 0.0;
        _hasInitialPositioned = false;
        _updateCurrentChapter();
        _showControls = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已切换到 ${result.displayName}')),
        );
      }
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('切换编码失败: $e')),
      );
      debugPrint('Encoding switch failed: $e\n$st');
    }
  }

  /// OCR 识别当前页并原地替换为文本
  Future<void> _onOcrCurrentPageReflow({bool automatic = false}) async {
    final book = _currentBook;
    final readerBook = _readerBook;
    if (book == null || readerBook == null) return;
    if (!_supportsOcrReflow()) return;
    if (!ref.read(proUnlockedProvider)) {
      // 自动 OCR 遇到未解锁时静默跳过，手动点击才提示。
      if (automatic) return;
      final unlocked = await ensurePro(context, ref, 'OCR 识别与重排');
      if (!unlocked || !mounted) return;
    }

    final currentPage = _currentPage;
    final removeWatermark = ref.read(readerSettingsProvider).ocrRemoveWatermark;

    // 预处理配置变化后旧结果不可复用：清空按页码建立的缓存。
    if (_ocrCacheWatermark != removeWatermark) {
      _ocrPageCache.clear();
      _ocrCacheWatermark = removeWatermark;
    }

    // 检查缓存
    if (_ocrPageCache.containsKey(currentPage)) {
      setState(() {}); // 已有缓存，刷新显示
      return;
    }

    // 显示进度（使用独立标志，避免 _isLoading 销毁 PageView 导致跳到第1页）
    setState(() => _isOcrProcessing = true);

    // 复用 OCR 引擎
    _ocrEngineAdapter ??= _OcrEngineAdapter();

    final ocrService = ocr_service.OcrReflowService(
      recognize: (pixels, width, height) async {
        final result =
            await _ocrEngineAdapter!.recognize(pixels, width, height);
        return (text: result.text, confidence: result.confidence);
      },
    );

    try {
      final chapter = await ocrService.recognizeSinglePage(
        filePath: book.filePath,
        format: book.format,
        pageNumber: currentPage,
        removeWatermark: removeWatermark,
      );

      if (mounted) {
        setState(() {
          _isOcrProcessing = false;
          if (chapter != null) {
            _ocrPageCache[currentPage] = chapter;
          }
        });

        if (chapter != null) {
          if (mounted && !automatic) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('OCR 识别完成，可调整字号'),
                duration: Duration(seconds: 1),
              ),
            );
          }
        } else {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('OCR 未识别到内容')),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isOcrProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('OCR 识别失败: $e')),
        );
      }
    }
  }

  Future<void> _saveAnnotation(
    String selected,
    int page,
    String? chapter,
    double progress, {
    String? color,
    String? note,
  }) async {
    final db = _readerDb;
    final bookId = _currentBook?.id;
    if (db == null || bookId == null) return;
    try {
      await db.createHighlight(
        bookId: bookId,
        chapterTitle: chapter,
        pageNumber: page,
        textContent: selected,
        startPosition: progress,
        endPosition: progress,
        color: color ?? '#FFEB3B',
        note: note,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(note == null ? '已添加高亮' : '已添加笔记')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('无法保存: $e')),
      );
    }
  }

  Future<void> _onNote(String selected, int page, String? chapter, double progress) async {
    String draft = '';
    final note = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('添加笔记'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '"$selected"',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (value) => draft = value,
              autofocus: true,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: '输入笔记内容...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(draft),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (mounted && note != null && note.trim().isNotEmpty) {
      await _saveAnnotation(selected, page, chapter, progress, note: note);
    }
  }

  Color _backgroundColor(ReaderTheme theme) {
    switch (theme) {
      case ReaderTheme.light:
        return Colors.white;
      case ReaderTheme.dark:
        return const Color(0xFF1A1A2E);
      case ReaderTheme.sepia:
        return const Color(0xFFF4ECD8);
      case ReaderTheme.eyeCare:
        return const Color(0xFFE8F0E0);
      case ReaderTheme.classic:
        return const Color(0xFFF5EFD6);
      case ReaderTheme.ink:
        return const Color(0xFF1C1C20);
      case ReaderTheme.warmDark:
        return const Color(0xFF211A14);
      case ReaderTheme.custom:
        return Colors.white;
    }
  }

  Color _textColor(ReaderTheme theme) {
    switch (theme) {
      case ReaderTheme.light:
        return const Color(0xFF1A1A1A);
      case ReaderTheme.dark:
        return const Color(0xFFCDD6F4);
      case ReaderTheme.sepia:
        return const Color(0xFF5B4636);
      case ReaderTheme.eyeCare:
        return const Color(0xFF3A5A3A);
      case ReaderTheme.classic:
        return const Color(0xFF3E2C1C);
      case ReaderTheme.ink:
        return const Color(0xFFB5C7C9);
      case ReaderTheme.warmDark:
        return const Color(0xFFD4C4A8);
      case ReaderTheme.custom:
        return const Color(0xFF1A1A1A);
    }
  }
}

class _SearchResult {
  final String chapterTitle;
  final String text;
  final int matchIndex;
  final int queryLength;
  final int chapterIndex;
  final int paragraphIndex;

  const _SearchResult({
    required this.chapterTitle,
    required this.text,
    required this.matchIndex,
    required this.queryLength,
    required this.chapterIndex,
    required this.paragraphIndex,
  });
}

class _SearchResultsSheet extends StatelessWidget {
  final List<_SearchResult> results;
  final ValueChanged<_SearchResult> onResultTap;

  const _SearchResultsSheet({
    required this.results,
    required this.onResultTap,
  });

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.4,
      minChildSize: 0.2,
      maxChildSize: 0.8,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                '找到 ${results.length} 个结果',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                itemCount: results.length,
                itemBuilder: (context, index) {
                  final result = results[index];
                  return ListTile(
                    dense: true,
                    title: Text(
                      result.text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                    subtitle: Text(
                      result.chapterTitle,
                      style: const TextStyle(fontSize: 11),
                    ),
                    onTap: () => onResultTap(result),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

/// PDF 页面图片渲染组件
class _PdfPageView extends StatefulWidget {
  final String? filePath;
  final int? pageNumber;
  final Color backgroundColor;
  final double zoomScale;
  final ValueChanged<double>? onZoomChanged;
  final ValueChanged<Matrix4>? onTransformChanged;
  final VoidCallback? onPrevPage;
  final VoidCallback? onNextPage;
  final Widget? child;
  final Matrix4? initialTransform;

  /// 自定义页面内容（漫画等图片序列）；为空时走 PDF 位图渲染。
  final WidgetBuilder? pageContentBuilder;

  const _PdfPageView({
    this.filePath,
    this.pageNumber,
    required this.backgroundColor,
    this.zoomScale = 1.0,
    this.onZoomChanged,
    this.onTransformChanged,
    this.onPrevPage,
    this.onNextPage,
    this.child,
    this.initialTransform,
    this.pageContentBuilder,
  }) : assert(filePath != null || child != null || pageContentBuilder != null,
         'Either filePath, child or pageContentBuilder must be provided');

  @override
  State<_PdfPageView> createState() => _PdfPageViewState();
}

class _PdfPageViewState extends State<_PdfPageView> {
  final TransformationController _transformController = TransformationController();
  Offset? _doubleTapPosition;
  Offset? _tapDownPosition;

  /// 手算双指缩放：当前手指位置与手势起始信息。
  ///
  /// 与文本缩放同样的原因：InteractiveViewer 内置的缩放手势会和外层 PageView 的
  /// 水平拖动争抢第一根手指，导致只拿到一指而失效。这里改为用 Listener 直接读取
  /// 两根手指的位置并手算矩阵，绕开手势竞技场。
  final Map<int, Offset> _pointers = {};
  double _pinchStartDistance = 0;
  Matrix4 _pinchBaseMatrix = Matrix4.identity();
  bool _manualPinching = false;

  /// 是否正在进行缩放/拖动手势。
  ///
  /// 手势进行中禁止依据外部 [Widget.zoomScale] 回写重置 transform：
  /// 因为持久化是异步的，[Widget.zoomScale] 会滞后于控制器实时值，
  /// 若此时回写会与用户手势对抗，导致双指缩放"被拉回"而失效。
  bool _isInteracting = false;

  /// 手势开始时锁定的 panEnabled 值。
  ///
  /// 关键：若在手势过程中动态切换 panEnabled（scale 跨过 1.05），
  /// InteractiveViewer.didUpdateWidget 会重建手势识别器，中断当前缩放手势，
  /// 导致双指缩放"松手即回弹"。手势开始时一次性确定，整个手势过程保持不变。
  bool _panLocked = false;

  /// 缓存当前页的渲染任务：父页面因 OCR 进度等重建时不能重复发起渲染，
  /// 否则页面会清空并多出一个加载圈。
  Future<Uint8List?>? _imageFuture;
  String? _imageKey;

  @override
  void initState() {
    super.initState();
    if (widget.initialTransform != null) {
      _transformController.value = widget.initialTransform!;
    } else if (widget.zoomScale != 1.0) {
      _transformController.value = Matrix4.identity()..scale(widget.zoomScale);
    }
    _transformController.addListener(_onTransformChanged);
  }

  void _onTransformChanged() {
    if (_isInteracting) return;
    final scale = _transformController.value.getMaxScaleOnAxis();
    if ((scale - widget.zoomScale).abs() > 0.01) {
      widget.onZoomChanged?.call(scale);
    }
  }

  void _onInteractionStart(_) {
    if (_manualPinching) return;
    _isInteracting = true;
    // 手势开始时锁定 panEnabled，避免手势中途切换导致中断
    _panLocked = _transformController.value.getMaxScaleOnAxis() > 1.05;
  }

  void _onInteractionEnd(_) {
    if (_manualPinching) return;
    _isInteracting = false;
    final scale = _transformController.value.getMaxScaleOnAxis();
    if ((scale - widget.zoomScale).abs() > 0.01) {
      widget.onZoomChanged?.call(scale);
    }
    widget.onTransformChanged?.call(_transformController.value.clone());
  }

  void _handlePointerDown(PointerDownEvent event) {
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length < 2 || _manualPinching) return;
    _manualPinching = true;
    _isInteracting = true;
    _pinchStartDistance = _pinchDistance();
    _pinchBaseMatrix = _transformController.value.clone();
    setState(() {});
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (!_pointers.containsKey(event.pointer)) return;
    _pointers[event.pointer] = event.localPosition;
    if (!_manualPinching ||
        _pointers.length < 2 ||
        _pinchStartDistance <= 0) {
      return;
    }
    final distance = _pinchDistance();
    if (!distance.isFinite || distance <= 0) return;
    final focal = _pinchFocal();
    final baseScale = _pinchBaseMatrix.getMaxScaleOnAxis();
    final targetScale =
        (baseScale * (distance / _pinchStartDistance)).clamp(0.5, 5.0);
    final factor = targetScale / baseScale;
    // 以两指中点为锚点，在起始矩阵基础上缩放：M' = T(F)·S(f)·T(-F)·M。
    _transformController.value = Matrix4.identity()
      ..translate(focal.dx, focal.dy)
      ..scale(factor)
      ..translate(-focal.dx, -focal.dy)
      ..multiply(_pinchBaseMatrix);
  }

  void _handlePointerUp(PointerEvent event) {
    _pointers.remove(event.pointer);
    if (_pointers.length >= 2 || !_manualPinching) return;
    _manualPinching = false;
    _pinchStartDistance = 0;
    _isInteracting = false;
    final scale = _transformController.value.getMaxScaleOnAxis();
    if ((scale - widget.zoomScale).abs() > 0.01) {
      widget.onZoomChanged?.call(scale);
    }
    widget.onTransformChanged?.call(_transformController.value.clone());
    setState(() {});
  }

  double _pinchDistance() {
    if (_pointers.length < 2) return 0;
    final points = _pointers.values.toList(growable: false);
    return (points[0] - points[1]).distance;
  }

  Offset _pinchFocal() {
    final points = _pointers.values.toList(growable: false);
    return (points[0] + points[1]) / 2;
  }

  /// 文件或页码变化时才重新渲染。
  Future<Uint8List?> _pageImageFuture(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final key = '${widget.filePath}|${widget.pageNumber}|${width.toStringAsFixed(1)}';
    if (_imageKey != key || _imageFuture == null) {
      _imageKey = key;
      _imageFuture = pdf_engine.PdfTextExtractor.renderPage(
        widget.filePath!,
        widget.pageNumber!,
        width: width * 2,
      );
    }
    return _imageFuture!;
  }

  @override
  void didUpdateWidget(covariant _PdfPageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isInteracting) return;
    // 外部 zoomScale 变化（如底栏滑块调整），更新缩放比例但保留平移偏移
    if (oldWidget.zoomScale != widget.zoomScale) {
      final currentScale = _transformController.value.getMaxScaleOnAxis();
      if ((currentScale - widget.zoomScale).abs() > 0.01) {
        final center = Offset(
          _transformController.value.getTranslation().x,
          _transformController.value.getTranslation().y,
        );
        _transformController.value = Matrix4.identity()
          ..translate(center.dx, center.dy)
          ..scale(widget.zoomScale);
      }
    }
  }

  @override
  void dispose() {
    _transformController.removeListener(_onTransformChanged);
    _transformController.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    if (_transformController.value != Matrix4.identity()) {
      _transformController.value = Matrix4.identity();
    } else if (_doubleTapPosition != null) {
      // 以双击点为中心放大 2.5 倍
      final pos = _doubleTapPosition!;
      final zoomed = Matrix4.identity()
        ..translate(-pos.dx * 1.5, -pos.dy * 1.5)
        ..scale(2.5);
      _transformController.value = zoomed;
    } else {
      _transformController.value = Matrix4.identity()..scale(2.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: widget.backgroundColor,
      // 用 AnimatedBuilder 监听缩放变化，动态切换 panEnabled：
      // 未放大时禁用 pan，让外层 PageView 能响应水平滑动翻页；
      // 放大时启用 pan，可平移内容，配合边缘点击翻页。
      child: Listener(
        onPointerDown: _handlePointerDown,
        onPointerMove: _handlePointerMove,
        onPointerUp: _handlePointerUp,
        onPointerCancel: _handlePointerUp,
        child: AnimatedBuilder(
          animation: _transformController,
          builder: (context, child) {
          // 手势进行中用锁定的值，避免 panEnabled 中途切换导致手势中断；
          // 非手势时用实时 scale（供双击放大后立即生效拖动）
          final scale = _transformController.value.getMaxScaleOnAxis();
          // 手算双指缩放期间强制关闭 pan，避免 InteractiveViewer 参与手势。
          final effectivePan = !_manualPinching &&
              (_isInteracting ? _panLocked : scale > 1.05);
          return InteractiveViewer(
            transformationController: _transformController,
            minScale: 0.5,
            maxScale: 5.0,
            // 缩放改由外层 Listener 手算，避免与外层 PageView 争夺手指。
            scaleEnabled: false,
            // 未放大时禁用 pan，让外层 PageView 能响应水平滑动翻页；
            // 放大时启用 pan，支持单指拖动，配合边缘点击翻页。
            panEnabled: effectivePan,
            boundaryMargin: const EdgeInsets.all(64),
            onInteractionStart: _onInteractionStart,
            onInteractionEnd: _onInteractionEnd,
            child: child!,
          );
        },
        child: widget.child ??
            GestureDetector(
              // 仅处理单击 / 双击，不参与 onScaleUpdate
              behavior: HitTestBehavior.translucent,
              onTapDown: (details) => _tapDownPosition = details.localPosition,
              onTap: () {
                final scale = _transformController.value.getMaxScaleOnAxis();
                // 放大状态下，左右边缘 1/6 区域单击翻页
                if (scale > 1.05 && _tapDownPosition != null) {
                  final screenWidth = MediaQuery.of(context).size.width;
                  final edgeWidth = screenWidth / 6;
                  if (_tapDownPosition!.dx < edgeWidth) {
                    widget.onPrevPage?.call();
                    return;
                  }
                  if (_tapDownPosition!.dx > screenWidth - edgeWidth) {
                    widget.onNextPage?.call();
                    return;
                  }
                }
                // 否则切换工具栏
                _ToggleHolder.of(context)?.call();
              },
              onDoubleTap: _handleDoubleTap,
              onDoubleTapDown: (details) => _doubleTapPosition = details.localPosition,
              child: widget.pageContentBuilder?.call(context) ??
                  FutureBuilder<Uint8List?>(
                future: _pageImageFuture(context),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError ||
                      !snapshot.hasData ||
                      snapshot.data == null) {
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.picture_as_pdf,
                            size: 64, color: Colors.grey),
                        const SizedBox(height: 8),
                        Text('第 ${widget.pageNumber} 页',
                            style: const TextStyle(color: Colors.grey)),
                      ],
                    );
                  }
                  return Center(
                    child: Image.memory(
                      snapshot.data!,
                      fit: BoxFit.contain,
                    ),
                  );
                },
              ),
            ),
          ),
      ),
    );
  }
}

/// 通过 InheritedWidget 在 _PdfPageView 和 _ReaderPageState 之间传递 toggle 回调
class _ToggleHolder extends InheritedWidget {
  final VoidCallback onToggle;

  const _ToggleHolder({
    required this.onToggle,
    required super.child,
  });

  static VoidCallback? of(BuildContext context) {
    final holder =
        context.dependOnInheritedWidgetOfExactType<_ToggleHolder>();
    return holder?.onToggle;
  }

  @override
  bool updateShouldNotify(_ToggleHolder oldWidget) =>
      oldWidget.onToggle != onToggle;
}

/// 图片阅读器组件：支持双指缩放 / 双击放大 / 单击切换工具栏
class _ImageViewerView extends StatefulWidget {
  final String filePath;
  final double zoomScale;
  final ValueChanged<double>? onZoomChanged;

  const _ImageViewerView({
    required this.filePath,
    this.zoomScale = 1.0,
    this.onZoomChanged,
  });

  @override
  State<_ImageViewerView> createState() => _ImageViewerViewState();
}

class _ImageViewerViewState extends State<_ImageViewerView> {
  final TransformationController _transformController = TransformationController();
  Offset? _doubleTapPosition;

  /// 是否正在进行缩放/拖动手势（防止异步持久化滞后导致 transform 被回写重置）。
  bool _isInteracting = false;

  @override
  void initState() {
    super.initState();
    if (widget.zoomScale != 1.0) {
      _transformController.value = Matrix4.identity()..scale(widget.zoomScale);
    }
    _transformController.addListener(_onTransformChanged);
  }

  void _onTransformChanged() {
    if (_isInteracting) return;
    final scale = _transformController.value.getMaxScaleOnAxis();
    if ((scale - widget.zoomScale).abs() > 0.01) {
      widget.onZoomChanged?.call(scale);
    }
  }

  void _onInteractionStart(_) => _isInteracting = true;

  void _onInteractionEnd(_) {
    _isInteracting = false;
    final scale = _transformController.value.getMaxScaleOnAxis();
    if ((scale - widget.zoomScale).abs() > 0.01) {
      widget.onZoomChanged?.call(scale);
    }
  }

  @override
  void didUpdateWidget(covariant _ImageViewerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isInteracting) return;
    if (oldWidget.zoomScale != widget.zoomScale) {
      final currentScale = _transformController.value.getMaxScaleOnAxis();
      if ((currentScale - widget.zoomScale).abs() > 0.01) {
        _transformController.value = Matrix4.identity()..scale(widget.zoomScale);
      }
    }
  }

  @override
  void dispose() {
    _transformController.removeListener(_onTransformChanged);
    _transformController.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    if (_transformController.value != Matrix4.identity()) {
      _transformController.value = Matrix4.identity();
    } else if (_doubleTapPosition != null) {
      final pos = _doubleTapPosition!;
      _transformController.value = Matrix4.identity()
        ..translate(-pos.dx * 1.5, -pos.dy * 1.5)
        ..scale(2.5);
    } else {
      _transformController.value = Matrix4.identity()..scale(2.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return InteractiveViewer(
      transformationController: _transformController,
      minScale: 0.5,
      maxScale: 5.0,
      scaleEnabled: true,
      // 图片格式无翻页，单指拖动常开
      panEnabled: true,
      boundaryMargin: const EdgeInsets.all(64),
      onInteractionStart: _onInteractionStart,
      onInteractionEnd: _onInteractionEnd,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => _ToggleHolder.of(context)?.call(),
        onDoubleTap: _handleDoubleTap,
        onDoubleTapDown: (details) => _doubleTapPosition = details.localPosition,
        child: Center(
          child: Image.file(
            File(widget.filePath),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.broken_image,
              size: 64,
              color: Colors.grey,
            ),
          ),
        ),
      ),
    );
  }
}

/// 音频播放器组件
class _AudioPlayerView extends StatefulWidget {
  final String filePath;
  final String title;
  final Color backgroundColor;
  final Color textColor;
  final VoidCallback onBack;

  /// 断点续播位置（毫秒）
  final int initialPositionMs;

  /// 打开后是否自动播放
  final bool autoPlay;

  /// 播放列表上一首/下一首；为 null 表示不可用
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  /// 播放位置保存回调（暂停/退出/播完时调用）
  final ValueChanged<Duration>? onSavePosition;

  const _AudioPlayerView({
    required this.filePath,
    required this.title,
    required this.backgroundColor,
    required this.textColor,
    required this.onBack,
    this.initialPositionMs = 0,
    this.autoPlay = false,
    this.onPrev,
    this.onNext,
    this.onSavePosition,
  });

  @override
  State<_AudioPlayerView> createState() => _AudioPlayerViewState();
}

class _AudioPlayerViewState extends State<_AudioPlayerView>
    with WidgetsBindingObserver {
  final AudioPlayer _player = AudioPlayer();
  bool _isReady = false;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  String? _error;
  bool _completedHandled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    try {
      _duration = await _player.setFilePath(widget.filePath) ?? Duration.zero;

      // 有历史进度且未接近结尾时续播
      final saved = Duration(milliseconds: widget.initialPositionMs);
      if (saved > Duration.zero &&
          _duration > const Duration(seconds: 1) &&
          saved < _duration - const Duration(seconds: 1)) {
        await _player.seek(saved);
      }

      _player.playerStateStream.listen((state) {
        if (!mounted) return;
        final wasPlaying = _isPlaying;
        setState(() {
          _isPlaying = state.playing;
        });
        // 暂停时保存一次位置；播完由 processingState 处理
        if (wasPlaying && !state.playing && !_completedHandled) {
          widget.onSavePosition?.call(_position);
        }
      });

      _player.processingStateStream.listen((state) {
        if (!mounted || _completedHandled) return;
        if (state == ProcessingState.completed) {
          _completedHandled = true;
          widget.onSavePosition?.call(Duration.zero);
          widget.onNext?.call();
        }
      });

      _player.positionStream.listen((position) {
        if (mounted) {
          setState(() {
            _position = position;
          });
        }
      });

      _player.durationStream.listen((duration) {
        if (mounted) {
          setState(() {
            _duration = duration ?? Duration.zero;
          });
        }
      });

      if (mounted) {
        setState(() {
          _isReady = true;
        });
      }
      if (widget.autoPlay) {
        unawaited(_player.play());
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '无法播放此音频文件: $e';
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && !_completedHandled) {
      widget.onSavePosition?.call(_position);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (!_completedHandled) {
      widget.onSavePosition?.call(_position);
    }
    _player.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _togglePlay() async {
    if (_isPlaying) {
      await _player.pause();
      return;
    }
    // 播完后再点播放，从头开始
    if (_completedHandled) {
      _completedHandled = false;
      await _player.seek(Duration.zero);
    }
    await _player.play();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: widget.backgroundColor,
      child: SafeArea(
        child: Column(
          children: [
            // 顶部栏
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back, color: widget.textColor),
                    onPressed: widget.onBack,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: widget.textColor,
                          ),
                        ),
                        if (_isReady)
                          Text(
                            _formatDuration(_duration),
                            style: TextStyle(
                              fontSize: 12,
                              color: widget.textColor.withValues(alpha: 0.5),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // 播放器主体
            Expanded(
              child: Center(
                child: _error != null
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.error_outline, size: 64,
                              color: widget.textColor.withValues(alpha: 0.4)),
                          const SizedBox(height: 16),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: widget.textColor.withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.music_note,
                            size: 96,
                            color: widget.textColor.withValues(alpha: 0.3),
                          ),
                          const SizedBox(height: 24),
                          // 进度条
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32),
                            child: Row(
                              children: [
                                Text(
                                  _formatDuration(_position),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: widget.textColor.withValues(alpha: 0.6),
                                  ),
                                ),
                                Expanded(
                                  child: SliderTheme(
                                    data: SliderThemeData(
                                      trackHeight: 4,
                                      thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 8,
                                      ),
                                      activeTrackColor: widget.textColor,
                                      inactiveTrackColor:
                                          widget.textColor.withValues(alpha: 0.2),
                                      thumbColor: widget.textColor,
                                    ),
                                    child: Slider(
                                      value: _duration.inMilliseconds > 0
                                          ? _position.inMilliseconds
                                              .clamp(0, _duration.inMilliseconds)
                                              .toDouble()
                                          : 0.0,
                                      max: _duration.inMilliseconds > 0
                                          ? _duration.inMilliseconds.toDouble()
                                          : 1.0,
                                      onChanged: _isReady
                                          ? (value) {
                                              _player.seek(
                                                Duration(
                                                  milliseconds: value.toInt(),
                                                ),
                                              );
                                            }
                                          : null,
                                    ),
                                  ),
                                ),
                                Text(
                                  _formatDuration(_duration),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: widget.textColor.withValues(alpha: 0.6),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          // 播放控制按钮
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                icon: Icon(
                                  Icons.skip_previous,
                                  size: 40,
                                  color: widget.textColor,
                                ),
                                disabledColor: widget.textColor.withValues(
                                  alpha: 0.2,
                                ),
                                onPressed: _isReady ? widget.onPrev : null,
                                tooltip: '上一首',
                              ),
                              IconButton(
                                icon: Icon(
                                  _isPlaying
                                      ? Icons.pause_circle_filled
                                      : Icons.play_circle_filled,
                                  size: 72,
                                  color: widget.textColor,
                                ),
                                onPressed: _isReady ? _togglePlay : null,
                              ),
                              IconButton(
                                icon: Icon(
                                  Icons.skip_next,
                                  size: 40,
                                  color: widget.textColor,
                                ),
                                disabledColor: widget.textColor.withValues(
                                  alpha: 0.2,
                                ),
                                onPressed: _isReady ? widget.onNext : null,
                                tooltip: '下一首',
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ML Kit 文字识别的轻量适配：负责 TextRecognizer 生命周期 + RGBA→PNG 临时文件→InputImage 转换。
///
/// 使用 google_mlkit_text_recognition（离线模型打包进 APK，无需 GMS）。
class _OcrEngineAdapter {
  TextRecognizer? _recognizer;
  bool _available = false;
  bool _triedInit = false;
  int _tempCounter = 0;

  /// 异步识别：RGBA 像素 → PNG 临时文件 → InputImage → ML Kit processImage。
  /// 若 OCR 不可用或识别失败，返回空文本。
  Future<({String text, double confidence})> recognize(
      Uint8List pixels, int width, int height) async {
    if (!_triedInit) {
      _triedInit = true;
      _tryInit();
    }
    if (!_available || _recognizer == null) {
      return (text: '', confidence: 0.0);
    }
    File? tempFile;
    try {
      // RGBA → Image → PNG bytes
      final img = image_lib.Image.fromBytes(
        width,
        height,
        pixels,
        format: image_lib.Format.rgba,
      );
      final pngBytes = image_lib.encodePng(img);

      // 写入临时文件
      final tempDir = await getTemporaryDirectory();
      tempFile = File(p.join(tempDir.path, 'ocr_input_${_tempCounter++}.png'));
      await tempFile.writeAsBytes(pngBytes, flush: true);

      // ML Kit 识别
      final inputImage = InputImage.fromFilePath(tempFile.path);
      final recognized = await _recognizer!.processImage(inputImage);

      // ML Kit TextBlock 不提供置信度，以是否有识别文本为准
      final confidence = recognized.text.isNotEmpty ? 1.0 : 0.0;

      return (text: recognized.text, confidence: confidence);
    } catch (_) {
      return (text: '', confidence: 0.0);
    } finally {
      // 清理临时文件
      if (tempFile != null) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  void _tryInit() {
    try {
      _recognizer =
          TextRecognizer(script: TextRecognitionScript.chinese);
      _available = true;
    } catch (_) {
      _available = false;
    }
  }

  void close() {
    _recognizer?.close();
    _recognizer = null;
    _available = false;
  }
}

