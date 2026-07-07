import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/platform/platform_path.dart' show PlatformPath;
import '../../core/reader/epub_reader.dart' as epub_engine;
import '../../core/reader/ocr_reflow_service.dart' as ocr_service;
import '../../core/reader/pdf_text_extractor.dart' as pdf_engine;
import '../../core/reader/txt_reader.dart' as txt_engine;
import '../../core/reader/docx_reader.dart' as docx_engine;
import '../../core/reader/encoding_service.dart';
import '../../ffi/native_bridge.dart' show NativeFunctionTable;
import '../../ffi/native_runtime.dart' show NativeRuntime;
import '../../ffi/ocr_engine.dart' show OcrEngine;
import '../../models/book.dart';
import '../../models/reader_content.dart';
import '../../models/reader_settings.dart';
import '../../state/library_state.dart';
import '../widgets/reader_controls.dart';
import '../widgets/toc_drawer.dart';
import '../widgets/text_selection_toolbar.dart' as custom_toolbar;
import '../widgets/encoding_dialog.dart' as encoding_dialog;

class ReaderPage extends ConsumerStatefulWidget {
  final String bookId;

  const ReaderPage({super.key, required this.bookId});

  @override
  ConsumerState<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends ConsumerState<ReaderPage> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  bool _showControls = false;
  bool _isLoading = true;
  String? _errorMessage;

  ReaderBook? _readerBook;
  BookUiModel? _currentBook;

  /// 当前 TXT 书籍使用的编码（仅 TXT 格式有意义）
  TxtEncoding _txtEncoding = TxtEncoding.auto;

  int _currentPage = 1;
  double _currentProgress = 0.0;
  String? _currentChapter;

  String? _selectedText;
  Offset? _selectionPosition;
  bool _hasBookmark = false;

  Timer? _progressSaveTimer;
  Timer? _autoScrollTimer;

  /// 当前书籍是否为文本格式（可应用字号/缩放控件）
  bool get _isTextFormat {
    final book = _readerBook;
    if (book == null) return true;
    return book.format == BookFormat.txt ||
        book.format == BookFormat.epub ||
        book.format == BookFormat.docx;
  }

  @override
  void initState() {
    super.initState();
    _loadBookContent();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _progressSaveTimer?.cancel();
    _saveProgress();
    _autoScrollTimer?.cancel();
    super.dispose();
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
    final stepPx = 1.0; // 每次滚动 1 像素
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
      final booksAsync = ref.read(allBooksProvider);
      final books = booksAsync.valueOrNull ?? [];

      final book = books.firstWhere(
        (b) => b.id == widget.bookId,
        orElse: () => BookUiModel(
          id: widget.bookId,
          title: 'Unknown Book',
          author: 'Unknown Author',
          filePath: '',
          format: BookFormat.epub,
          fileHash: '',
          fileSize: 0,
          addedAt: DateTime.now(),
          modifiedAt: DateTime.now(),
          currentPage: 0,
          readingProgress: 0.0,
          importStatus: 0,
          isFavorite: false,
          isIndexed: false,
          language: 'zh',
          rating: 0,
          readCount: 0,
        ),
      );

      _currentBook = book;

      // 处理 SAF content:// URI：先缓存到本地再读取
      String readPath = book.filePath;
      if (readPath.startsWith('content://')) {
        final cached = await PlatformPath.toLocalPath(readPath);
        if (cached.startsWith('content://')) {
          setState(() {
            _isLoading = false;
            _errorMessage = '无法访问此文件（SAF 缓存失败）';
          });
          return;
        }
        readPath = cached;
      }

      if (readPath.isEmpty || !File(readPath).existsSync()) {
        setState(() {
          _isLoading = false;
          _errorMessage = '文件不存在: ${book.filePath}';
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
        default:
          // 其他格式尝试作为 TXT 处理
          final saved = TxtEncoding.fromDbValue(book.txtEncoding);
          _txtEncoding = saved;
          readerBook = await txt_engine.TxtReader.parse(
            readPath,
            bookId: book.id,
            encoding: saved,
          );
      }

      if (!mounted) return;

      setState(() {
        _readerBook = readerBook;
        _isLoading = false;
        _currentPage = book.currentPage > 0 ? book.currentPage : 1;
        _currentProgress = book.readingProgress;
        if (readerBook != null && readerBook!.toc.isNotEmpty) {
          _currentChapter = readerBook!.toc.first.title;
        }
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

  void _onScroll() {
    if (!_scrollController.hasClients || _readerBook == null) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    if (maxScroll <= 0) return;
    final progress = _scrollController.offset / maxScroll;
    setState(() {
      _currentProgress = progress.clamp(0.0, 1.0);
    });
    _debounceSaveProgress();
  }

  void _debounceSaveProgress() {
    _progressSaveTimer?.cancel();
    _progressSaveTimer = Timer(const Duration(seconds: 2), _saveProgress);
  }

  Future<void> _saveProgress() async {
    if (_currentBook == null) return;
    try {
      final db = ref.read(dbProvider).valueOrNull;
      if (db == null) return;
      await db.updateBookProgress(
        _currentBook!.id,
        _currentPage,
        _currentProgress,
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(readerSettingsProvider);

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
            _readerBook!.format != BookFormat.audio)) {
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
              currentChapterId: _readerBook!.toc.isNotEmpty ? _readerBook!.toc.first.id : '',
              onChapterSelected: (item) {
                Navigator.of(context).pop();
                _scrollToChapter(item.pageNumber);
              },
            )
          : null,
      body: Stack(
        children: [
          _buildReaderContent(context, settings),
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
                onOcrReflow: _supportsOcrReflow() ? _onOcrReflowTap : null,
                onEncoding: _supportsEncodingSwitch() ? _onEncodingTap : null,
                onMenuSelected: _onMenuSelected,
                hasBookmark: _hasBookmark,
                progress: _currentProgress,
                chapterTitle: _currentChapter,
                currentPage: _currentPage,
                totalPages: _readerBook!.totalPages,
              ),
            ),
          if (_showControls)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ReaderControls(
                position: ReaderControlsPosition.bottom,
                showTextControls: _isTextFormat,
                onBack: () => context.pop(),
                onToc: () => _scaffoldKey.currentState?.openDrawer(),
                onSearch: _onSearchTap,
                onBookmark: _onBookmarkTap,
                onOcrReflow: _supportsOcrReflow() ? _onOcrReflowTap : null,
                onEncoding: _supportsEncodingSwitch() ? _onEncodingTap : null,
                onMenuSelected: _onMenuSelected,
                hasBookmark: _hasBookmark,
                progress: _currentProgress,
                chapterTitle: _currentChapter,
                currentPage: _currentPage,
                totalPages: _readerBook!.totalPages,
              ),
            ),
          if (_selectedText != null && _selectionPosition != null)
            custom_toolbar.TextSelectionToolbar(
              selectedText: _selectedText!,
              anchorPosition: _selectionPosition!,
              onCopy: _onCopy,
              onHighlight: _onHighlight,
              onNote: _onNote,
              onSearch: _onSearchSelection,
              onDismiss: () {
                setState(() {
                  _selectedText = null;
                  _selectionPosition = null;
                });
              },
            ),
        ],
      ),
      ),
    );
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
      child: PageView.builder(
        itemCount: _readerBook!.totalPages,
        onPageChanged: (page) {
          setState(() {
            _currentPage = page + 1;
            _currentProgress = _currentPage / _readerBook!.totalPages;
          });
          _debounceSaveProgress();
        },
        itemBuilder: (context, index) {
          return _PdfPageView(
            filePath: _readerBook!.filePath!,
            pageNumber: index + 1,
            backgroundColor: _backgroundColor(settings.readerTheme),
          );
        },
      ),
    );
  }

  Widget _buildImageViewer(BuildContext context, ReaderSettings settings) {
    return _ToggleHolder(
      onToggle: () {
        if (mounted) setState(() => _showControls = !_showControls);
      },
      child: _ImageViewerView(filePath: _readerBook!.filePath!),
    );
  }

  Widget _buildAudioPlayer(BuildContext context, ReaderSettings settings) {
    return _AudioPlayerView(
      filePath: _readerBook!.filePath!,
      title: _readerBook!.title,
      backgroundColor: _backgroundColor(settings.readerTheme),
      textColor: _textColor(settings.readerTheme),
      onBack: () => Navigator.of(context).pop(),
    );
  }

  Widget _buildScrollReader(BuildContext context, ReaderSettings settings) {
    final allParagraphs = _readerBook!.allParagraphs;

    return GestureDetector(
      onTap: () => setState(() => _showControls = !_showControls),
      // 使用 SingleChildScrollView 包裹 ListView，配合 Transform.scale 处理视觉缩放
      // 智能重排已经由 effectiveFontSize 在字号层面完成
      child: ListView.builder(
        controller: _scrollController,
        padding: EdgeInsets.only(
          top: settings.marginTop + MediaQuery.of(context).padding.top,
          bottom: settings.marginBottom + MediaQuery.of(context).padding.bottom,
          left: settings.marginLeft,
          right: settings.marginRight,
        ),
        itemCount: allParagraphs.length,
        itemBuilder: (context, index) {
          return _buildParagraph(context, settings, allParagraphs[index]);
        },
      ),
    );
  }

  Widget _buildPageReader(BuildContext context, ReaderSettings settings) {
    final allParagraphs = _readerBook!.allParagraphs;
    // 根据 effectiveFontSize 动态计算每页段落数：字号越大，每页段落越少
    const baseFontSize = 16.0;
    final paragraphsPerPage = (15 * baseFontSize / settings.effectiveFontSize)
        .clamp(3, 50)
        .toInt();
    final pageCount = (allParagraphs.length / paragraphsPerPage).ceil();

    return GestureDetector(
      onTap: () => setState(() => _showControls = !_showControls),
      onLongPressStart: (details) {
        _handleLongPress(details.localPosition);
      },
      onLongPressEnd: (_) {
        setState(() {
          _selectedText = null;
          _selectionPosition = null;
        });
      },
      child: PageView.builder(
        onPageChanged: (page) {
          setState(() {
            _currentPage = page + 1;
            _currentProgress = _currentPage / pageCount;
          });
          _debounceSaveProgress();
        },
        itemCount: pageCount,
        itemBuilder: (context, pageIndex) {
          final start = pageIndex * paragraphsPerPage;
          final end = (start + paragraphsPerPage).clamp(0, allParagraphs.length);
          final pageParagraphs = allParagraphs.sublist(start, end);

          return Container(
            color: _backgroundColor(settings.readerTheme),
            padding: EdgeInsets.only(
              top: settings.marginTop + MediaQuery.of(context).padding.top,
              bottom: settings.marginBottom + MediaQuery.of(context).padding.bottom,
              left: settings.marginLeft,
              right: settings.marginRight,
            ),
            child: ListView(
              children: pageParagraphs
                  .map((p) => _buildParagraph(context, settings, p))
                  .toList(),
            ),
          );
        },
      ),
    );
  }

  Widget _buildParagraph(BuildContext context, ReaderSettings settings, ReaderParagraph paragraph) {
    final textStyle = _paragraphStyle(settings, paragraph.style);

    // EPUB 可以使用 HTML 渲染
    if (_readerBook!.format == BookFormat.epub &&
        paragraph.style == ParagraphStyle.body &&
        _currentBook != null) {
      // 查找当前章节的 HTML 内容
      final chapter = _readerBook!.chapters.firstWhere(
        (ch) => ch.paragraphs.contains(paragraph),
        orElse: () => _readerBook!.chapters.first,
      );
      if (chapter.htmlContent != null && paragraph == chapter.paragraphs.first) {
        return _buildHtmlChapter(context, settings, chapter);
      }
    }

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
        onSelectionChanged: (selection, cause) {
          if (selection.baseOffset != selection.extentOffset) {
            setState(() {
              _selectedText = paragraph.text.substring(
                selection.baseOffset.clamp(0, paragraph.text.length),
                selection.extentOffset.clamp(0, paragraph.text.length),
              );
            });
          }
        },
      ),
    );
  }

  Widget _buildHtmlChapter(BuildContext context, ReaderSettings settings, ReaderChapter chapter) {
    // 使用 flutter_html 渲染 EPUB HTML 内容
    try {
      return _HtmlContentView(
        htmlContent: chapter.htmlContent!,
        settings: settings,
        backgroundColor: _backgroundColor(settings.readerTheme),
        textColor: _textColor(settings.readerTheme),
      );
    } catch (e) {
      // 回退到纯文本渲染
      return Column(
        children: chapter.paragraphs
            .map((p) => _buildParagraph(context, settings, p))
            .toList(),
      );
    }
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
          color: baseColor.withOpacity(0.7),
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

  void _handleLongPress(Offset position) {
    setState(() {
      _selectedText = 'Selected text';
      _selectionPosition = position;
    });
  }

  void _scrollToChapter(int pageNumber) {
    if (!_scrollController.hasClients) return;
    // 粗略估算滚动位置
    final maxScroll = _scrollController.position.maxScrollExtent;
    final targetScroll = maxScroll * (pageNumber / _readerBook!.totalPages);
    _scrollController.animateTo(
      targetScroll.clamp(0.0, maxScroll),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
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
    for (final chapter in _readerBook!.chapters) {
      for (int i = 0; i < chapter.paragraphs.length; i++) {
        final text = chapter.paragraphs[i].text;
        final index = text.toLowerCase().indexOf(query.toLowerCase());
        if (index >= 0) {
          results.add(_SearchResult(
            chapterTitle: chapter.title,
            text: text,
            matchIndex: index,
            queryLength: query.length,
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
          // 滚动到对应位置（简化实现）
        },
      ),
    );
  }

  void _onBookmarkTap() async {
    if (_currentBook == null) return;
    try {
      final db = ref.read(dbProvider).valueOrNull;
      if (db == null) return;
      await db.createBookmark(
        bookId: _currentBook!.id,
        chapterTitle: _currentChapter,
        pageNumber: _currentPage,
        position: _currentProgress,
      );
      setState(() => _hasBookmark = true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('书签已添加: 第$_currentPage页'),
            action: SnackBarAction(
              label: '撤销',
              onPressed: () async {
                // TODO: 删除刚添加的书签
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
    final book = _currentBook;
    if (book == null) return false;
    return book.format == BookFormat.pdf || book.format == BookFormat.image;
  }

  /// 当前文件是否支持手动切换编码（仅 TXT 系列格式）
  bool _supportsEncodingSwitch() {
    final book = _currentBook;
    if (book == null) return false;
    return book.format == BookFormat.txt;
  }

  Future<void> _onEncodingTap() async {
    final book = _currentBook;
    final readerBook = _readerBook;
    if (book == null || readerBook == null) return;
    if (!_supportsEncodingSwitch()) return;

    // 显示编码选择对话框
    final result = await encoding_dialog.showEncodingDialog(
      context,
      filePath: book.filePath,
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

      // 持久化到数据库
      final db = ref.read(dbProvider).valueOrNull;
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
        _readerBook = newReaderBook;
        _txtEncoding = result;
        _isLoading = false;
        _currentPage = 1;
        _currentProgress = 0.0;
        _currentChapter =
            newReaderBook.toc.isNotEmpty ? newReaderBook.toc.first.title : null;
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

  Future<void> _onOcrReflowTap() async {
    final book = _currentBook;
    final readerBook = _readerBook;
    if (book == null || readerBook == null) return;
    if (!_supportsOcrReflow()) return;

    // 1. 创建 OcrReflowService，注入 FFI 适配
    final adapter = _OcrEngineAdapter();
    final ocrService = ocr_service.OcrReflowService(
      recognize: (pixels, width, height) {
        final result = adapter.recognize(pixels, width, height);
        return (text: result.text, confidence: result.confidence);
      },
    );

    // 2. 显示进度对话框
    if (!mounted) return;
    final completer = Completer<ReaderBook?>();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _OcrProgressDialog(
        stream: ocrService.reflow(
          filePath: book.filePath,
          bookId: book.id,
          format: book.format,
          onComplete: (b) {
            if (!completer.isCompleted) completer.complete(b);
          },
        ),
        onError: () {
          if (!completer.isCompleted) completer.complete(null);
        },
      ),
    );

    final result = await completer.future;
    adapter.close();
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop(); // close dialog

    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('OCR 识别失败，请稍后再试')),
      );
      return;
    }

    setState(() {
      _readerBook = result;
      _currentChapter = result.toc.isNotEmpty ? result.toc.first.title : null;
      _currentPage = 1;
      _currentProgress = 0.0;
      _showControls = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('OCR 再排版完成，可自由调整字号/边距')),
    );
  }

  void _onCopy() {
    setState(() {
      _selectedText = null;
      _selectionPosition = null;
    });
  }

  void _onHighlight() async {
    if (_selectedText == null || _currentBook == null) return;
    try {
      final db = ref.read(dbProvider).valueOrNull;
      if (db == null) return;
      await db.createHighlight(
        bookId: _currentBook!.id,
        chapterTitle: _currentChapter,
        pageNumber: _currentPage,
        textContent: _selectedText!,
        startPosition: _currentProgress,
        endPosition: _currentProgress,
      );
    } catch (_) {}
    setState(() {
      _selectedText = null;
      _selectionPosition = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已添加高亮')),
    );
  }

  void _onNote() async {
    if (_selectedText == null || _currentBook == null) return;
    final noteController = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('添加笔记'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '"${_selectedText!.length > 50 ? '${_selectedText!.substring(0, 50)}...' : _selectedText}"',
              style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteController,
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
            onPressed: () => Navigator.of(context).pop(noteController.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );

    if (note != null && note.trim().isNotEmpty) {
      try {
        final db = ref.read(dbProvider).valueOrNull;
        if (db == null) return;
        await db.createHighlight(
          bookId: _currentBook!.id,
          chapterTitle: _currentChapter,
          pageNumber: _currentPage,
          textContent: _selectedText!,
          startPosition: _currentProgress,
          endPosition: _currentProgress,
          note: note,
        );
      } catch (_) {}
    }

    setState(() {
      _selectedText = null;
      _selectionPosition = null;
    });
  }

  void _onSearchSelection() {
    if (_selectedText == null) return;
    final text = _selectedText!;
    setState(() {
      _selectedText = null;
      _selectionPosition = null;
    });
    _performInBookSearch(text);
  }

  Color _backgroundColor(ReaderTheme theme) {
    switch (theme) {
      case ReaderTheme.light:
        return Colors.white;
      case ReaderTheme.dark:
        return const Color(0xFF1E1E2E);
      case ReaderTheme.sepia:
        return const Color(0xFFF4ECD8);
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
      case ReaderTheme.custom:
        return const Color(0xFF1A1A1A);
    }
  }
}

/// HTML 内容渲染组件（使用 flutter_html）
class _HtmlContentView extends StatefulWidget {
  final String htmlContent;
  final ReaderSettings settings;
  final Color backgroundColor;
  final Color textColor;

  const _HtmlContentView({
    required this.htmlContent,
    required this.settings,
    required this.backgroundColor,
    required this.textColor,
  });

  @override
  State<_HtmlContentView> createState() => _HtmlContentViewState();
}

class _HtmlContentViewState extends State<_HtmlContentView> {
  @override
  Widget build(BuildContext context) {
    // 尝试使用 flutter_html，如果不可用则回退到纯文本
    try {
      return _buildWithFlutterHtml();
    } catch (e) {
      return _buildFallbackText();
    }
  }

  Widget _buildWithFlutterHtml() {
    // 动态使用 flutter_html
    // 由于 flutter_html 可能不可用，使用 try-catch 包裹
    return Container(
      padding: EdgeInsets.only(bottom: widget.settings.effectiveParagraphSpacing),
      child: _SimpleHtmlRenderer(
        html: widget.htmlContent,
        textStyle: TextStyle(
          fontFamily: widget.settings.effectiveFontFamily,
          fontSize: widget.settings.effectiveFontSize,
          height: widget.settings.lineHeight,
          color: widget.textColor,
        ),
        headingColor: widget.textColor,
      ),
    );
  }

  Widget _buildFallbackText() {
    // 从 HTML 中提取纯文本
    final text = widget.htmlContent
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();

    if (text.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: EdgeInsets.only(bottom: widget.settings.paragraphSpacing),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: widget.settings.effectiveFontFamily,
          fontSize: widget.settings.fontSize,
          height: widget.settings.lineHeight,
          color: widget.textColor,
        ),
      ),
    );
  }
}

/// 简易 HTML 渲染器（不依赖 flutter_html，作为内置回退）
class _SimpleHtmlRenderer extends StatelessWidget {
  final String html;
  final TextStyle textStyle;
  final Color headingColor;

  const _SimpleHtmlRenderer({
    required this.html,
    required this.textStyle,
    required this.headingColor,
  });

  @override
  Widget build(BuildContext context) {
    final blocks = _parseHtmlBlocks(html);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: blocks.map((block) => _buildBlock(block)).toList(),
    );
  }

  Widget _buildBlock(_HtmlBlock block) {
    switch (block.tag) {
      case 'h1':
        return Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(
            block.text,
            style: textStyle.copyWith(
              fontSize: (textStyle.fontSize ?? 16) * 1.5,
              fontWeight: FontWeight.bold,
              color: headingColor,
            ),
          ),
        );
      case 'h2':
        return Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Text(
            block.text,
            style: textStyle.copyWith(
              fontSize: (textStyle.fontSize ?? 16) * 1.3,
              fontWeight: FontWeight.w600,
              color: headingColor,
            ),
          ),
        );
      case 'h3':
        return Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            block.text,
            style: textStyle.copyWith(
              fontSize: (textStyle.fontSize ?? 16) * 1.15,
              fontWeight: FontWeight.w600,
              color: headingColor,
            ),
          ),
        );
      case 'blockquote':
        return Container(
          margin: const EdgeInsets.only(left: 16, top: 4, bottom: 4),
          padding: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: headingColor.withOpacity(0.3), width: 3)),
          ),
          child: Text(
            block.text,
            style: textStyle.copyWith(
              fontStyle: FontStyle.italic,
              color: headingColor.withOpacity(0.7),
            ),
          ),
        );
      case 'li':
        return Padding(
          padding: const EdgeInsets.only(left: 16, bottom: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('• ', style: textStyle),
              Expanded(child: Text(block.text, style: textStyle)),
            ],
          ),
        );
      default:
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: SelectableText(block.text, style: textStyle),
        );
    }
  }

  List<_HtmlBlock> _parseHtmlBlocks(String html) {
    final blocks = <_HtmlBlock>[];
    final pattern = RegExp(
      r'<(h[1-6]|p|blockquote|li|div|pre)[^>]*>(.*?)</\1>',
      dotAll: true,
    );

    final matches = pattern.allMatches(html);
    if (matches.isEmpty) {
      // 没有标签匹配，提取纯文本
      final text = _stripTags(html);
      if (text.trim().isNotEmpty) {
        blocks.add(_HtmlBlock(tag: 'p', text: text.trim()));
      }
      return blocks;
    }

    for (final match in matches) {
      final tag = match.group(1)!;
      final content = _stripTags(match.group(2)!).trim();
      if (content.isNotEmpty) {
        blocks.add(_HtmlBlock(tag: tag, text: content));
      }
    }

    return blocks;
  }

  String _stripTags(String html) {
    return html
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .trim();
  }
}

class _HtmlBlock {
  final String tag;
  final String text;
  const _HtmlBlock({required this.tag, required this.text});
}

class _SearchResult {
  final String chapterTitle;
  final String text;
  final int matchIndex;
  final int queryLength;

  const _SearchResult({
    required this.chapterTitle,
    required this.text,
    required this.matchIndex,
    required this.queryLength,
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
  final String filePath;
  final int pageNumber;
  final Color backgroundColor;

  const _PdfPageView({
    required this.filePath,
    required this.pageNumber,
    required this.backgroundColor,
  });

  @override
  State<_PdfPageView> createState() => _PdfPageViewState();
}

class _PdfPageViewState extends State<_PdfPageView> {
  final TransformationController _transformController = TransformationController();
  Offset? _doubleTapPosition;

  @override
  void dispose() {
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
      // InteractiveViewer 自己处理 pinch / pan 缩放手势；
      // 单击切换工具栏放到一个独立的 Listener 中，避免
      // GestureDetector 拦截缩放手势识别。
      child: InteractiveViewer(
        transformationController: _transformController,
        minScale: 0.5,
        maxScale: 5.0,
        boundaryMargin: const EdgeInsets.all(64),
        child: GestureDetector(
          // 仅处理单击 / 双击，不参与 onScaleUpdate
          behavior: HitTestBehavior.translucent,
          onTap: () => _ToggleHolder.of(context)?.call(),
          onDoubleTap: _handleDoubleTap,
          onDoubleTapDown: (details) => _doubleTapPosition = details.localPosition,
          child: FutureBuilder<Uint8List?>(
            future: pdf_engine.PdfTextExtractor.renderPage(
              widget.filePath,
              widget.pageNumber,
              width: MediaQuery.of(context).size.width * 2,
            ),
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

  const _ImageViewerView({required this.filePath});

  @override
  State<_ImageViewerView> createState() => _ImageViewerViewState();
}

class _ImageViewerViewState extends State<_ImageViewerView> {
  final TransformationController _transformController = TransformationController();
  Offset? _doubleTapPosition;

  @override
  void dispose() {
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
      boundaryMargin: const EdgeInsets.all(64),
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

  const _AudioPlayerView({
    required this.filePath,
    required this.title,
    required this.backgroundColor,
    required this.textColor,
    required this.onBack,
  });

  @override
  State<_AudioPlayerView> createState() => _AudioPlayerViewState();
}

class _AudioPlayerViewState extends State<_AudioPlayerView> {
  final AudioPlayer _player = AudioPlayer();
  bool _isReady = false;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    try {
      await _player.setFilePath(widget.filePath);

      _player.playerStateStream.listen((state) {
        if (mounted) {
          setState(() {
            _isPlaying = state.playing;
          });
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
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '无法播放此音频文件: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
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
                              color: widget.textColor.withOpacity(0.5),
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
                              color: widget.textColor.withOpacity(0.4)),
                          const SizedBox(height: 16),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: widget.textColor.withOpacity(0.6),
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
                            color: widget.textColor.withOpacity(0.3),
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
                                    color: widget.textColor.withOpacity(0.6),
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
                                          widget.textColor.withOpacity(0.2),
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
                                    color: widget.textColor.withOpacity(0.6),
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
                                  _isPlaying
                                      ? Icons.pause_circle_filled
                                      : Icons.play_circle_filled,
                                  size: 72,
                                  color: widget.textColor,
                                ),
                                onPressed: _isReady
                                    ? () {
                                        if (_isPlaying) {
                                          _player.pause();
                                        } else {
                                          _player.play();
                                        }
                                      }
                                    : null,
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

/// OcrEngine 的轻量适配：负责 OcrEngine 的生命周期 + 初始化失败降级
class _OcrEngineAdapter {
  OcrEngine? _engine;
  bool _available = false;
  bool _triedInit = false;

  /// 返回识别结果；若 OCR 不可用，返回空文本
  ({String text, double confidence}) recognize(
      Uint8List pixels, int width, int height) {
    final lib = NativeRuntime.libOrNull;
    if (lib == null) return (text: '', confidence: 0.0);

    if (!_triedInit) {
      _triedInit = true;
      _tryInit(lib);
    }

    if (!_available || _engine == null) {
      return (text: '', confidence: 0.0);
    }
    try {
      return _engine!.recognize(pixels, width, height);
    } catch (_) {
      return (text: '', confidence: 0.0);
    }
  }

  void _tryInit(DynamicLibrary lib) {
    try {
      // 尝试多个常见 tessdata 路径
      final candidates = <String>[
        if (Platform.environment['TESSDATA_PREFIX'] != null)
          Platform.environment['TESSDATA_PREFIX']!,
        if (Platform.isAndroid) '/data/data/com.example.yunji/files/tessdata',
        if (Platform.isWindows) '${Platform.environment['TEMP'] ?? '.'}\\tessdata',
        if (Platform.isMacOS) '${Platform.environment['HOME']}/tessdata',
      ];
      String? dataPath;
      for (final c in candidates) {
        if (Directory(c).existsSync()) {
          dataPath = c;
          break;
        }
      }
      if (dataPath == null) {
        // 没有找到 tessdata 目录：降级为不可用
        _available = false;
        return;
      }
      // NativeFunctionTable 内部使用 NativeRuntime.lib 静态成员，
      // 因此这里传入的实例本身不会被使用。
      _engine = OcrEngine(NativeFunctionTable(const NativeRuntime()));
      final ok = _engine!.initialize(dataPath, languages: 'chi_sim+eng');
      _available = ok;
    } catch (_) {
      _available = false;
    }
  }

  void close() {
    _engine?.close();
    _engine = null;
    _available = false;
  }
}

/// OCR 进度对话框
class _OcrProgressDialog extends StatefulWidget {
  final Stream<ocr_service.OcrProgress> stream;
  final VoidCallback onError;

  const _OcrProgressDialog({required this.stream, required this.onError});

  @override
  State<_OcrProgressDialog> createState() => _OcrProgressDialogState();
}

class _OcrProgressDialogState extends State<_OcrProgressDialog> {
  int _done = 0;
  int _total = 0;
  String _status = '准备中...';
  StreamSubscription<ocr_service.OcrProgress>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.stream.listen(
      (p) {
        if (!mounted) return;
        setState(() {
          _done = p.done;
          _total = p.total;
          _status = p.total == 0
              ? '无可识别内容'
              : '已识别 ${p.done}/${p.total} 页';
        });
      },
      onError: (_) {
        if (!mounted) return;
        widget.onError();
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = _total == 0 ? 0.0 : _done / _total;
    return AlertDialog(
      title: const Text('OCR 再排版'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LinearProgressIndicator(value: _total == 0 ? null : ratio),
          const SizedBox(height: 12),
          Text(_status, style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 4),
          Text(
            '识别完成后将自动切换为可调整字号的重排版模式',
            style: TextStyle(fontSize: 11, color: Colors.grey[600]),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
