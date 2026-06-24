import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/book.dart';
import '../widgets/text_selection_toolbar.dart' as custom_toolbar;

class PdfReaderPage extends ConsumerStatefulWidget {
  final BookUiModel book;

  const PdfReaderPage({super.key, required this.book});

  @override
  ConsumerState<PdfReaderPage> createState() => _PdfReaderPageState();
}

class _PdfReaderPageState extends ConsumerState<PdfReaderPage> {
  final PageController _pageController = PageController();
  final TransformationController _transformController = TransformationController();
  final ScrollController _thumbnailController = ScrollController();

  bool _showThumbnails = false;
  int _currentPage = 1;
  final int _totalPages = 50;

  String? _selectedText;
  Offset? _selectionPosition;
  final List<Rect> _searchHighlights = [];
  bool _showSearchResults = false;

  final List<String> _searchResults = [];

  @override
  void initState() {
    super.initState();
    _currentPage = widget.book.currentPage > 0 ? widget.book.currentPage : 1;
  }

  @override
  void dispose() {
    _pageController.dispose();
    _transformController.dispose();
    _thumbnailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            _buildPdfViewer(context),
            _buildTopControls(context),
            if (_showThumbnails) _buildThumbnailBar(context),
            if (_showSearchResults && _searchHighlights.isNotEmpty)
              ..._searchHighlights.map(_buildSearchHighlight),
            if (_selectedText != null && _selectionPosition != null)
              custom_toolbar.TextSelectionToolbar(
                selectedText: _selectedText!,
                anchorPosition: _selectionPosition!,
                onCopy: () => setState(() {
                  _selectedText = null;
                  _selectionPosition = null;
                }),
                onHighlight: () => setState(() {
                  _selectedText = null;
                  _selectionPosition = null;
                }),
                onDismiss: () => setState(() {
                  _selectedText = null;
                  _selectionPosition = null;
                }),
              ),
            _buildSearchResultsPanel(context),
          ],
        ),
      ),
    );
  }

  Widget _buildPdfViewer(BuildContext context) {
    // 重要：InteractiveViewer 已经处理 pinch / scale / pan 手势，
    // 外层不能再用 GestureDetector 包裹，否则 onScaleUpdate 会和
    // InteractiveViewer 抢手势，导致放大/缩小拖动失效。
    // 这里把 onTap / onLongPress 放到 InteractiveViewer 内部 widget
    // 的外层（与子 PageView 平级，但缩放手势交给 InteractiveViewer）。
    return InteractiveViewer(
      transformationController: _transformController,
      minScale: 0.5,
      maxScale: 4.0,
      boundaryMargin: const EdgeInsets.all(80),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _showThumbnails = !_showThumbnails),
        onLongPressStart: (details) {
          setState(() {
            _selectedText = 'PDF text selection sample';
            _selectionPosition = details.localPosition;
          });
        },
        onLongPressEnd: (_) {},
        child: PageView.builder(
          controller: _pageController,
          onPageChanged: (page) {
            setState(() => _currentPage = page + 1);
            _scrollThumbnailToCurrent();
            // 翻页时重置缩放，避免单页放大后切页出现位置错乱
            if (_transformController.value != Matrix4.identity()) {
              _transformController.value = Matrix4.identity();
            }
          },
          itemCount: _totalPages,
          itemBuilder: (context, index) => _buildPdfPage(context, index + 1),
        ),
      ),
    );
  }

  Widget _buildPdfPage(BuildContext context, int pageNumber) {
    return Container(
      margin: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Center(
        child: CustomPaint(
          size: Size.infinite,
          painter: _PdfPagePainter(
            pageNumber: pageNumber,
            highlights: pageNumber == _currentPage ? _searchHighlights : [],
          ),
        ),
      ),
    );
  }

  Widget _buildTopControls(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withOpacity(0.6),
              Colors.transparent,
            ],
          ),
        ),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => Navigator.of(context).pop(),
            ),
            Text(
              widget.book.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            IconButton(
              icon: const Icon(Icons.search, color: Colors.white),
              onPressed: _showSearchDialog,
            ),
            IconButton(
              icon: Icon(
                _showThumbnails ? Icons.view_list : Icons.grid_view,
                color: Colors.white,
              ),
              onPressed: () => setState(() => _showThumbnails = !_showThumbnails),
            ),
            Text(
              '$_currentPage/$_totalPages',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildThumbnailBar(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        height: 100,
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.85),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white30,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: _thumbnailController,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                itemCount: _totalPages,
                itemBuilder: (context, index) {
                  final pageNum = index + 1;
                  final isCurrent = pageNum == _currentPage;
                  return GestureDetector(
                    onTap: () => _navigateToPage(pageNum),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 56,
                      height: 72,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: isCurrent ? Colors.blue.shade700 : Colors.white10,
                        borderRadius: BorderRadius.circular(4),
                        border: isCurrent
                            ? Border.all(color: Colors.blue.shade300, width: 2)
                            : null,
                      ),
                      child: Center(
                        child: Text(
                          '$pageNum',
                          style: TextStyle(
                            color: isCurrent ? Colors.white : Colors.white54,
                            fontSize: 11,
                            fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchHighlight(Rect rect) {
    return Positioned(
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.yellow.withOpacity(0.3),
          borderRadius: BorderRadius.circular(2),
          border: Border.all(color: Colors.orange.withOpacity(0.6), width: 1),
        ),
      ),
    );
  }

  Widget _buildSearchResultsPanel(BuildContext context) {
    if (_searchResults.isEmpty || !_showSearchResults) {
      return const SizedBox.shrink();
    }

    return Positioned(
      left: 0,
      right: 0,
      top: 48,
      child: Container(
        height: 200,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.95),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ListView.builder(
          padding: const EdgeInsets.all(8),
          itemCount: _searchResults.length,
          itemBuilder: (context, index) {
            return ListTile(
              dense: true,
              title: Text(
                _searchResults[index],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
              subtitle: const Text(
                'Page 1 · Score: 0.95',
                style: TextStyle(fontSize: 11),
              ),
              onTap: () {
                _navigateToPage(1);
                setState(() => _showSearchResults = false);
              },
            );
          },
        ),
      ),
    );
  }

  void _showSearchDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Search in PDF'),
        content: TextField(
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Enter search term...',
          ),
          onSubmitted: (value) {
            Navigator.of(context).pop();
            setState(() {
              _searchHighlights.clear();
              _searchHighlights.add(const Rect.fromLTWH(40, 120, 200, 20));
              _searchHighlights.add(const Rect.fromLTWH(80, 200, 150, 20));
              _searchResults.clear();
              _searchResults.add('...found matching text with $value...');
              _searchResults.add('...another occurrence of $value...');
              _showSearchResults = true;
            });
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  void _navigateToPage(int page) {
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        page - 1,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
      );
    }
    setState(() => _currentPage = page);
  }

  void _scrollThumbnailToCurrent() {
    if (_thumbnailController.hasClients) {
      final offset = (_currentPage - 1) * 62.0;
      final maxScroll = _thumbnailController.position.maxScrollExtent;
      _thumbnailController.animateTo(
        offset.clamp(0.0, maxScroll),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
      );
    }
  }
}

class _PdfPagePainter extends CustomPainter {
  final int pageNumber;
  final List<Rect> highlights;

  _PdfPagePainter({
    required this.pageNumber,
    required this.highlights,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = Colors.white;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), bgPaint);

    final textPainter = TextPainter(
      textDirection: TextDirection.ltr,
    );

    textPainter.text = TextSpan(
      text: 'PDF Page $pageNumber',
      style: const TextStyle(
        fontSize: 24,
        color: Color(0xFFCCCCCC),
        fontWeight: FontWeight.w300,
      ),
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(
        (size.width - textPainter.width) / 2,
        (size.height - textPainter.height) / 2,
      ),
    );

    for (final rect in highlights) {
      final highlightPaint = Paint()
        ..color = Colors.yellow.withOpacity(0.35)
        ..style = PaintingStyle.fill;
      canvas.drawRect(
        Rect.fromLTWH(
          rect.left,
          rect.top,
          rect.width,
          rect.height,
        ),
        highlightPaint,
      );

      final borderPaint = Paint()
        ..color = Colors.orange.withOpacity(0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawRect(
        Rect.fromLTWH(
          rect.left,
          rect.top,
          rect.width,
          rect.height,
        ),
        borderPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PdfPagePainter oldDelegate) {
    return pageNumber != oldDelegate.pageNumber ||
        highlights != oldDelegate.highlights;
  }
}