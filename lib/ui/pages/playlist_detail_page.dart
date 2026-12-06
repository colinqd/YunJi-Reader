import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/book.dart';
import '../../state/library_state.dart';

/// 播放列表详情页：条目排序、添加/移除、连续播放
class PlaylistDetailPage extends ConsumerWidget {
  final String playlistId;

  const PlaylistDetailPage({super.key, required this.playlistId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlist = ref.watch(playlistByIdProvider(playlistId)).valueOrNull;
    final itemsAsync = ref.watch(playlistItemsProvider(playlistId));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          playlist?.name ?? '播放列表',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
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
            onSelected: (value) async {
              switch (value) {
                case 'rename':
                  if (playlist != null) {
                    _showRenameDialog(context, ref, playlist.name);
                  }
                  break;
                case 'delete':
                  _confirmDelete(context, ref, playlist?.name ?? '');
                  break;
              }
            },
            itemBuilder: (context) => const [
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
      ),
      body: itemsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.playlist_add, size: 64, color: Colors.grey),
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
                child: ReorderableListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: items.length,
                  onReorder: (oldIndex, newIndex) =>
                      _onReorder(context, ref, items, oldIndex, newIndex),
                  itemBuilder: (context, index) {
                    final book = items[index];
                    return _PlaylistItemTile(
                      key: ValueKey(book.id),
                      index: index,
                      book: book,
                      onPlay: () => _playFrom(context, items, index),
                      onRemove: () async {
                        final db = await ref.read(dbProvider.future);
                        await db.removeBookFromPlaylist(playlistId, book.id);
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _playFrom(BuildContext context, List<BookUiModel> items, int index) {
    final book = items[index];
    context.push(
      '/reader/${book.id}?playlistId=$playlistId&autoplay=1',
    );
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
      allowedExtensions: const [
        'mp3',
        'wav',
        'ogg',
        'flac',
        'aac',
        'm4a',
      ],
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
              builder: (_, value, __) => Column(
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
      builder: (ctx) => AlertDialog(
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
      builder: (ctx) => AlertDialog(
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
  final VoidCallback onPlay;
  final VoidCallback onRemove;

  const _PlaylistItemTile({
    super.key,
    required this.index,
    required this.book,
    required this.onPlay,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final isAudio = book.format == BookFormat.audio;
    return ListTile(
      leading: CircleAvatar(
        child: Icon(isAudio ? Icons.headphones : Icons.menu_book_outlined),
      ),
      title: Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${index + 1}. ${book.formatDisplayName} · ${book.author}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: PopupMenuButton<String>(
        onSelected: (value) async {
          switch (value) {
            case 'read':
              context.push('/reader/${book.id}');
              break;
            case 'remove':
              onRemove();
              break;
          }
        },
        itemBuilder: (context) => const [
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
      onTap: onPlay,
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
    final existing = (ref.watch(playlistItemsProvider(widget.playlistId)).valueOrNull ?? [])
        .map((book) => book.id)
        .toSet();
    final candidates = allBooks.where((book) {
      if (!book.supportsPlaylist || existing.contains(book.id)) return false;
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
              child: candidates.isEmpty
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
