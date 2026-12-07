import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:go_router/go_router.dart';

import '../../core/library/book_deletion.dart';
import '../../l10n/app_localizations.dart';
import '../../state/library_state.dart';
import '../../state/search_history_provider.dart';
import '../../core/search/search_engine.dart' as search_engine;
import '../widgets/delete_confirm_dialog.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selectedBookIds = {};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final searchResults = ref.watch(searchResultsProvider);
    final searchHistory = ref.watch(searchHistoryProvider);

    final results =
        searchResults.valueOrNull ?? const <search_engine.SearchResult>[];

    return PopScope(
      canPop: _selectedBookIds.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedBookIds.isNotEmpty) {
          setState(_selectedBookIds.clear);
        }
      },
      child: Scaffold(
        appBar:
            _selectedBookIds.isNotEmpty
                ? _buildSelectionAppBar(results)
                : AppBar(
                  title: TextField(
                    controller: _searchController,
                    autofocus: true,
                    style: theme.textTheme.bodyLarge,
                    decoration: InputDecoration(
                      hintText: l10n.searchHint,
                      border: InputBorder.none,
                      filled: false,
                      suffixIcon:
                          _searchController.text.isNotEmpty
                              ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  ref
                                      .read(searchResultsProvider.notifier)
                                      .search('');
                                },
                              )
                              : const Icon(Icons.search, size: 20),
                    ),
                    onChanged: (value) {
                      ref.read(searchResultsProvider.notifier).search(value);
                    },
                  ),
                ),
        body:
            _searchController.text.isEmpty
                ? _buildHistoryView(context, theme, searchHistory)
                : searchResults.when(
                  data: (results) => _buildResultsView(context, theme, results),
                  loading:
                      () => const Center(child: CircularProgressIndicator()),
                  error:
                      (error, _) => Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.error_outline,
                              size: 48,
                              color: Colors.red.shade300,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              l10n.commonError,
                              style: theme.textTheme.bodyLarge,
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton(
                              onPressed: () {
                                ref
                                    .read(searchResultsProvider.notifier)
                                    .search(_searchController.text);
                              },
                              child: Text(l10n.commonRetry),
                            ),
                          ],
                        ),
                      ),
                ),
      ),
    );
  }

  AppBar _buildSelectionAppBar(List<search_engine.SearchResult> results) {
    final ids = results.map((result) => result.bookId).toSet();
    final selectedCount = _selectedBookIds.intersection(ids).length;
    final allSelected = ids.isNotEmpty && selectedCount == ids.length;
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: '退出多选',
        onPressed: () => setState(_selectedBookIds.clear),
      ),
      title: Text('已选择 $selectedCount 项'),
      actions: [
        IconButton(
          icon: Icon(allSelected ? Icons.deselect : Icons.select_all),
          tooltip: allSelected ? '取消全选' : '全选',
          onPressed: () {
            setState(() {
              if (allSelected) {
                _selectedBookIds.clear();
              } else {
                _selectedBookIds
                  ..clear()
                  ..addAll(ids);
              }
            });
          },
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: '删除选中的书籍',
          onPressed:
              selectedCount == 0
                  ? null
                  : () =>
                      _deleteBooks(_selectedBookIds.intersection(ids).toList()),
        ),
      ],
    );
  }

  Future<void> _deleteBooks(List<String> bookIds) async {
    if (bookIds.isEmpty) return;
    final allBooks = ref.read(allBooksProvider).valueOrNull ?? [];
    final books = allBooks.where((book) => bookIds.contains(book.id)).toList();
    if (books.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('书籍已不存在')));
      setState(_selectedBookIds.clear);
      return;
    }
    final result = await showDeleteConfirmDialog(
      context,
      title: '删除书籍',
      message:
          books.length == 1
              ? '确定要删除「${books.first.title}」吗？\n将同时从书库和所有播放列表移除。'
              : '确定要删除选中的 ${books.length} 本书籍吗？\n将同时从书库和所有播放列表移除。',
      allowDeleteFiles: true,
    );
    if (result == null) return;
    try {
      final db = await ref.read(dbProvider.future);
      final deleted = await deleteBooksPermanently(
        db,
        books,
        deleteLocalFiles: result.deleteLocalFiles,
      );
      if (!mounted) return;
      setState(_selectedBookIds.clear);
      ref.read(searchResultsProvider.notifier).search(_searchController.text);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(deleted.summary)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('删除失败：$e')));
    }
  }

  void _toggleSelection(String bookId) {
    setState(() {
      if (!_selectedBookIds.remove(bookId)) {
        _selectedBookIds.add(bookId);
      }
    });
  }

  Widget _buildHistoryView(
    BuildContext context,
    ThemeData theme,
    List<String> searchHistory,
  ) {
    final l10n = context.l10n;
    if (searchHistory.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search,
              size: 64,
              color: theme.colorScheme.primary.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.searchHint,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.searchEmpty,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                l10n.searchRecent,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextButton(
                onPressed:
                    () => ref.read(searchHistoryProvider.notifier).clear(),
                child: Text(l10n.searchClearRecent),
              ),
            ],
          ),
        ),
        ...searchHistory
            .take(10)
            .map(
              (query) => ListTile(
                dense: true,
                leading: Icon(
                  Icons.history,
                  size: 18,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                ),
                title: Text(query, style: theme.textTheme.bodyMedium),
                onTap: () {
                  _searchController.text = query;
                  ref.read(searchResultsProvider.notifier).search(query);
                  ref.read(searchHistoryProvider.notifier).add(query);
                },
              ),
            ),
      ],
    );
  }

  Widget _buildResultsView(
    BuildContext context,
    ThemeData theme,
    List<search_engine.SearchResult> results,
  ) {
    if (results.isEmpty && _searchController.text.isNotEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off,
              size: 64,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
            ),
            const SizedBox(height: 16),
            Text(
              context.l10n.searchNoResults,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: results.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final result = results[index];
        return _buildResultCard(context, theme, result);
      },
    );
  }

  Widget _buildResultCard(
    BuildContext context,
    ThemeData theme,
    search_engine.SearchResult result,
  ) {
    final isSelected = _selectedBookIds.contains(result.bookId);
    final card = Card(
      color:
          isSelected
              ? theme.colorScheme.secondaryContainer.withValues(alpha: 0.35)
              : null,
      child: InkWell(
        onTap: () {
          if (_selectedBookIds.isNotEmpty) {
            _toggleSelection(result.bookId);
            return;
          }
          ref.read(searchHistoryProvider.notifier).add(_searchController.text);
          context.push('/reader/${result.bookId}');
        },
        onLongPress: () => _toggleSelection(result.bookId),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 52,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      color: theme.colorScheme.surfaceContainerHighest,
                    ),
                    child: Center(
                      child: Icon(
                        Icons.book,
                        size: 20,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.3,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          result.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        if (result.author != null)
                          Text(
                            result.author!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.5,
                              ),
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: theme.colorScheme.primary.withValues(alpha: 0.1),
                    ),
                    child: Text(
                      '${(result.score * 100).toStringAsFixed(0)}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              if (result.snippet != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                  ),
                  child: RichText(
                    text: _buildHighlightedText(
                      result.snippet!,
                      _searchController.text,
                      theme,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (_selectedBookIds.isNotEmpty) return card;
    return Slidable(
      endActionPane: ActionPane(
        motion: const ScrollMotion(),
        extentRatio: 0.28,
        children: [
          SlidableAction(
            onPressed: (_) => _deleteBooks([result.bookId]),
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
            icon: Icons.delete_outline,
            label: '删除',
          ),
        ],
      ),
      child: card,
    );
  }

  TextSpan _buildHighlightedText(
    String snippet,
    String query,
    ThemeData theme,
  ) {
    if (query.isEmpty) {
      return TextSpan(
        text: snippet,
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 12,
          height: 1.4,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
        ),
      );
    }

    final lowerSnippet = snippet.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final spans = <InlineSpan>[];
    int start = 0;

    while (true) {
      final index = lowerSnippet.indexOf(lowerQuery, start);
      if (index == -1) {
        spans.add(
          TextSpan(
            text: snippet.substring(start),
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12,
              height: 1.4,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
        );
        break;
      }

      if (index > start) {
        spans.add(
          TextSpan(
            text: snippet.substring(start, index),
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12,
              height: 1.4,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
        );
      }

      spans.add(
        TextSpan(
          text: snippet.substring(index, index + query.length),
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            height: 1.4,
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.bold,
            backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.1),
          ),
        ),
      );

      start = index + query.length;
    }

    return TextSpan(children: spans);
  }
}
