import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:go_router/go_router.dart';

import '../../core/library/book_deletion.dart';
import '../../models/book.dart';
import '../../state/library_state.dart';
import '../widgets/delete_confirm_dialog.dart';

/// 播放列表详情页：条目排序、添加/移除、连续播放
class PlaylistDetailPage extends ConsumerStatefulWidget {
  final String playlistId;

  const PlaylistDetailPage({super.key, required this.playlistId});

  @override
  ConsumerState<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

class _PlaylistDetailPageState extends ConsumerState<PlaylistDetailPage> {
  final Set<String> _selected = {};

  bool get _isSelecting => _selected.isNotEmpty;

  String get playlistId => widget.playlistId;

  @override
  Widget build(BuildContext context) {
    final playlist = ref.watch(playlistByIdProvider(playlistId)).valueOrNull;
    final itemsAsync = ref.watch(playlistItemsProvider(playlistId));

    return PopScope(
      canPop: !_isSelecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isSelecting) {
          setState(_selected.clear);
        }
      },
      child: Scaffold(
        appBar:
            _isSelecting
                ? _buildSelectionAppBar(itemsAsync.valueOrNull ?? const [])
                : _buildMainAppBar(context, playlist?.name ?? '播放列表'),
        body: itemsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('加载失败：$e')),
          data: (items) {
            if (items.isEmpty) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.playlist_add,
                      size: 64,
                      color: Colors.grey,
                    ),
                    const SizedBox(height: 12),
                    const Text('列表还是空的'),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => _showAddBooksDialog(context, ref),
                      icon: const Icon(Icons.add),
                      label: const Text('从书库添加'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => _addFromFiles(context, ref),
                      icon: const Icon(Icons.folder_open),
                      label: const Text('从文件添加'),
                    ),
                  ],
                ),
              );
            }
            return Column(
              children: [
                if (!_isSelecting)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _playFrom(context, items, 0),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('播放全部'),
                      ),
                    ),
                  ),
                Expanded(
                  child: SlidableAutoCloseBehavior(
                    child: ReorderableListView.builder(
                      padding: const EdgeInsets.only(bottom: 24),
                      buildDefaultDragHandles: false,
                      itemCount: items.length,
                      onReorder: (oldIndex, newIndex) {
                        if (_isSelecting) return;
                        _onReorder(context, ref, items, oldIndex, newIndex);
                      },
                      itemBuilder: (context, index) {
                        final book = items[index];
                        final isSelected = _selected.contains(book.id);
                        final tile = _PlaylistItemTile(
                          index: index,
                          book: book,
                          isSelected: isSelected,
                          isSelecting: _isSelecting,
                          onTap: () {
                            if (_isSelecting) {
                              _toggleSelection(book.id);
                            } else {
                              _playFrom(context, items, index);
                            }
                          },
                          onLongPress: () => _toggleSelection(book.id),
                          onRemove:
                              () => _removeFromPlaylist(context, items, [book]),
                        );
                        return Slidable(
                          key: ValueKey(book.id),
                          enabled: !_isSelecting,
                          endActionPane: ActionPane(
                            motion: const ScrollMotion(),
                            extentRatio: 0.28,
                            children: [
                              SlidableAction(
                                onPressed:
                                    (_) => _removeFromPlaylist(context, items, [
                                      book,
                                    ]),
                                backgroundColor:
                                    Theme.of(context).colorScheme.error,
                                foregroundColor:
                                    Theme.of(context).colorScheme.onError,
                                icon: Icons.remove_circle_outline,
                                label: '移除',
                              ),
                            ],
                          ),
                          child: tile,
                        );
                      },
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  AppBar _buildMainAppBar(BuildContext context, String name) {
    return AppBar(
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(
          icon: const Icon(Icons.playlist_add),
          tooltip: '从书库添加',
          onPressed: () => _showAddBooksDialog(context, ref),
        ),
        IconButton(
          icon: const Icon(Icons.folder_open),
          tooltip: '从文件添加',
          onPressed: () => _addFromFiles(context, ref),
        ),
        PopupMenuButton<String>(
          onSelected: (value) {
            switch (value) {
              case 'rename':
                _showRenameDialog(context, ref, name);
                break;
              case 'delete':
                _confirmDelete(context, ref, name);
                break;
            }
          },
          itemBuilder:
              (context) => const [
                PopupMenuItem(
                  value: 'rename',
                  child: ListTile(
                    leading: Icon(Icons.edit_outlined),
                    title: Text('重命名'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: ListTile(
                    leading: Icon(Icons.delete_outline),
                    title: Text('删除播放列表'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
        ),
      ],
    );
  }

  AppBar _buildSelectionAppBar(List<BookUiModel> items) {
    final ids = items.map((item) => item.id).toSet();
    final selectedCount = _selected.intersection(ids).length;
    final allSelected = ids.isNotEmpty && selectedCount == ids.length;
    final selectedBooks =
        items.where((item) => _selected.contains(item.id)).toList();
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: '退出多选',
        onPressed: () => setState(_selected.clear),
      ),
      title: Text('已选择 $selectedCount 项'),
      actions: [
        IconButton(
          icon: Icon(allSelected ? Icons.deselect : Icons.select_all),
          tooltip: allSelected ? '取消全选' : '全选',
          onPressed: () {
            setState(() {
              if (allSelected) {
                _selected.clear();
              } else {
                _selected
                  ..clear()
                  ..addAll(ids);
              }
            });
          },
        ),
        IconButton(
          icon: const Icon(Icons.playlist_remove),
          tooltip: '从列表移除',
          onPressed:
              selectedCount == 0
                  ? null
                  : () => _removeFromPlaylist(context, items, selectedBooks),
        ),
        PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'deleteForever') {
              _deletePermanently(context, selectedBooks);
            }
          },
          itemBuilder:
              (context) => const [
                PopupMenuItem(
                  value: 'deleteForever',
                  child: ListTile(
                    leading: Icon(Icons.delete_forever, color: Colors.red),
                    title: Text(
                      '删除书籍及本地文件',
                      style: TextStyle(color: Colors.red),
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
        ),
      ],
    );
  }

  void _toggleSelection(String id) {
    setState(() {
      if (!_selected.remove(id)) {
        _selected.add(id);
      }
    });
  }

  /// 从播放列表移除，并提供撤销（恢复到原顺序）。
  Future<void> _removeFromPlaylist(
    BuildContext context,
    List<BookUiModel> allItems,
    List<BookUiModel> toRemove,
  ) async {
    if (toRemove.isEmpty) return;
    final db = await ref.read(dbProvider.future);
    for (final book in toRemove) {
      await db.removeBookFromPlaylist(playlistId, book.id);
    }
    if (!context.mounted) return;
    setState(_selected.clear);

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          toRemove.length == 1
              ? '已从列表移除「${toRemove.first.title}」'
              : '已从列表移除 ${toRemove.length} 项',
        ),
        action: SnackBarAction(
          label: '撤销',
          onPressed: () async {
            for (final book in toRemove) {
              await db.addBookToPlaylist(playlistId, book.id);
            }
            // 恢复原有顺序
            await db.reorderPlaylistItems(
              playlistId,
              allItems.map((book) => book.id).toList(),
            );
          },
        ),
      ),
    );
  }

  Future<void> _deletePermanently(
    BuildContext context,
    List<BookUiModel> books,
  ) async {
    if (books.isEmpty) return;
    final result = await showDeleteConfirmDialog(
      context,
      title: '删除书籍',
      message: '确定删除选中的 ${books.length} 本书籍吗？\n将同时从书库和所有播放列表移除。',
      allowDeleteFiles: true,
    );
    if (result == null || !context.mounted) return;
    try {
      final db = await ref.read(dbProvider.future);
      final deleted = await deleteBooksPermanently(
        db,
        books,
        deleteLocalFiles: result.deleteLocalFiles,
      );
      if (!context.mounted) return;
      setState(_selected.clear);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(deleted.summary)));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('删除失败：$e')));
    }
  }

  void _playFrom(BuildContext context, List<BookUiModel> items, int index) {
    final book = items[index];
    context.push('/reader/${book.id}?playlistId=$playlistId&autoplay=1');
  }

  Future<void> _onReorder(
    BuildContext context,
    WidgetRef ref,
    List<BookUiModel> items,
    int oldIndex,
    int newIndex,
  ) async {
    if (newIndex > oldIndex) newIndex -= 1;
    final reordered = List<BookUiModel>.from(items);
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    try {
      final db = await ref.read(dbProvider.future);
      await db.reorderPlaylistItems(
        playlistId,
        reordered.map((book) => book.id).toList(),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('排序失败：$e')));
      }
    }
  }

  Future<void> _showAddBooksDialog(BuildContext context, WidgetRef ref) async {
    final added = await showDialog<int>(
      context: context,
      builder: (_) => _AddBooksDialog(playlistId: playlistId),
    );
    if (added != null && added > 0 && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('已添加 $added 本书')));
    }
  }

  /// 从系统文件浏览器中选择音频文件：先导入书库，再加入当前播放列表。
  Future<void> _addFromFiles(BuildContext context, WidgetRef ref) async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      // 当前 App 可播放的格式（视频格式尚未支持）
      allowedExtensions: const ['mp3', 'wav', 'ogg', 'flac', 'aac', 'm4a'],
      allowMultiple: true,
      withData: false,
    );
    if (result == null || result.files.isEmpty) return;
    if (!context.mounted) return;

    final service = await ref.read(libraryServiceProvider.future);
    if (service == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('书库服务未就绪，无法导入文件')));
      }
      return;
    }
    final db = await ref.read(dbProvider.future);
    if (!context.mounted) {
      return;
    }
    final files = result.files;
    final progress = ValueNotifier<int>(0);
    NavigatorState? dialogNavigator;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          dialogNavigator = Navigator.of(ctx);
          return AlertDialog(
            title: const Text('正在添加'),
            content: ValueListenableBuilder<int>(
              valueListenable: progress,
              builder:
                  (_, value, __) => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LinearProgressIndicator(
                        value: files.isEmpty ? 0 : value / files.length,
                      ),
                      const SizedBox(height: 12),
                      Text('已处理 $value / ${files.length} 个文件'),
                    ],
                  ),
            ),
          );
        },
      ),
    );

    var added = 0;
    var failed = 0;
    for (final file in files) {
      try {
        final path = file.path;
        if (path == null || path.isEmpty) {
          throw StateError('无法读取文件路径');
        }
        final book = await service.importBook(path);
        if (book == null) {
          failed++;
        } else {
          await db.addBookToPlaylist(playlistId, book.id);
          added++;
        }
      } catch (_) {
        failed++;
      }
      progress.value++;
    }
    progress.dispose();
    dialogNavigator?.pop();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '已添加 $added 个文件到播放列表${failed > 0 ? '，$failed 个失败' : ''}',
          ),
        ),
      );
    }
  }

  void _showRenameDialog(BuildContext context, WidgetRef ref, String oldName) {
    final controller = TextEditingController(text: oldName);
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('重命名播放列表'),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '输入新名称',
                border: OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () async {
                  final name = controller.text.trim();
                  if (name.isEmpty || name == oldName) {
                    Navigator.of(ctx).pop();
                    return;
                  }
                  try {
                    final db = await ref.read(dbProvider.future);
                    await db.renamePlaylist(playlistId, name);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  } catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(
                        ctx,
                      ).showSnackBar(SnackBar(content: Text('重命名失败：$e')));
                    }
                  }
                },
                child: const Text('保存'),
              ),
            ],
          ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, String name) {
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('删除播放列表'),
            content: Text('确定要删除"$name"吗？\n只会删除列表本身，不会删除书籍文件。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    final db = await ref.read(dbProvider.future);
                    await db.deletePlaylist(playlistId);
                    if (context.mounted) {
                      context.pop();
                      messenger.showSnackBar(
                        const SnackBar(content: Text('已删除播放列表')),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      messenger.showSnackBar(
                        SnackBar(content: Text('删除失败：$e')),
                      );
                    }
                  }
                },
                child: const Text('删除'),
              ),
            ],
          ),
    );
  }
}

class _PlaylistItemTile extends StatelessWidget {
  final int index;
  final BookUiModel book;
  final bool isSelected;
  final bool isSelecting;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onRemove;

  const _PlaylistItemTile({
    required this.index,
    required this.book,
    required this.isSelected,
    required this.isSelecting,
    required this.onTap,
    required this.onLongPress,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAudio = book.format == BookFormat.audio;
    return ListTile(
      selected: isSelected,
      selectedTileColor: theme.colorScheme.secondary.withValues(alpha: 0.10),
      leading: CircleAvatar(
        child: Icon(
          isSelected
              ? Icons.check
              : (isAudio ? Icons.headphones : Icons.menu_book_outlined),
        ),
      ),
      title: Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${index + 1}. ${book.formatDisplayName} · ${book.author}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing:
          isSelecting
              ? null
              : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      switch (value) {
                        case 'read':
                          context.push('/reader/${book.id}');
                          break;
                        case 'remove':
                          onRemove();
                          break;
                      }
                    },
                    itemBuilder:
                        (context) => const [
                          PopupMenuItem(
                            value: 'read',
                            child: ListTile(
                              leading: Icon(Icons.menu_book),
                              title: Text('打开阅读'),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          PopupMenuItem(
                            value: 'remove',
                            child: ListTile(
                              leading: Icon(Icons.remove_circle_outline),
                              title: Text('从列表移除'),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ],
                  ),
                  ReorderableDragStartListener(
                    index: index,
                    child: const Padding(
                      padding: EdgeInsets.only(left: 4, right: 8),
                      child: Icon(Icons.drag_handle),
                    ),
                  ),
                ],
              ),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

/// 从书库中选择可加入播放列表的书籍（音频 + 支持 TTS 的文本书）
class _AddBooksDialog extends ConsumerStatefulWidget {
  final String playlistId;

  const _AddBooksDialog({required this.playlistId});

  @override
  ConsumerState<_AddBooksDialog> createState() => _AddBooksDialogState();
}

class _AddBooksDialogState extends ConsumerState<_AddBooksDialog> {
  final TextEditingController _controller = TextEditingController();
  final Set<String> _selected = {};
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allBooks = ref.watch(allBooksProvider).valueOrNull ?? [];
    final existing =
        (ref.watch(playlistItemsProvider(widget.playlistId)).valueOrNull ?? [])
            .map((book) => book.id)
            .toSet();
    final candidates =
        allBooks.where((book) {
          if (!book.supportsPlaylist || existing.contains(book.id)) {
            return false;
          }
          if (_query.isEmpty) return true;
          final q = _query.toLowerCase();
          return book.title.toLowerCase().contains(q) ||
              book.author.toLowerCase().contains(q);
        }).toList();

    return AlertDialog(
      title: const Text('添加书籍'),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          children: [
            TextField(
              controller: _controller,
              decoration: const InputDecoration(
                hintText: '搜索书名或作者',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (value) => setState(() => _query = value.trim()),
            ),
            const SizedBox(height: 8),
            Expanded(
              child:
                  candidates.isEmpty
                      ? const Center(
                        child: Text(
                          '没有可添加的书籍',
                          style: TextStyle(color: Colors.grey),
                        ),
                      )
                      : ListView.builder(
                        itemCount: candidates.length,
                        itemBuilder: (context, index) {
                          final book = candidates[index];
                          final checked = _selected.contains(book.id);
                          return CheckboxListTile(
                            value: checked,
                            dense: true,
                            secondary: Icon(
                              book.format == BookFormat.audio
                                  ? Icons.headphones
                                  : Icons.menu_book_outlined,
                            ),
                            title: Text(
                              book.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(book.formatDisplayName),
                            onChanged: (value) {
                              setState(() {
                                if (value ?? false) {
                                  _selected.add(book.id);
                                } else {
                                  _selected.remove(book.id);
                                }
                              });
                            },
                          );
                        },
                      ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _selected.isEmpty ? null : _confirm,
          child: Text('添加 (${_selected.length})'),
        ),
      ],
    );
  }

  Future<void> _confirm() async {
    try {
      final db = await ref.read(dbProvider.future);
      for (final bookId in _selected) {
        await db.addBookToPlaylist(widget.playlistId, bookId);
      }
      if (mounted) Navigator.of(context).pop(_selected.length);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('添加失败：$e')));
      }
    }
  }
}
