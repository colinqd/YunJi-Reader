import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/database.dart'
    show PlaylistSummary, PlaylistsCompanion;
import '../../state/library_state.dart';

/// 播放列表总览页
class PlaylistsPage extends ConsumerStatefulWidget {
  const PlaylistsPage({super.key});

  @override
  ConsumerState<PlaylistsPage> createState() => _PlaylistsPageState();
}

class _PlaylistsPageState extends ConsumerState<PlaylistsPage> {
  final Set<String> _selected = {};

  bool get _isSelecting => _selected.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final playlists = ref.watch(playlistsProvider);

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
                ? _buildSelectionAppBar(playlists.valueOrNull ?? [])
                : _buildMainAppBar(),
        body: playlists.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('加载播放列表失败：$e')),
          data: (items) {
            if (items.isEmpty) {
              return const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.queue_music, size: 64, color: Colors.grey),
                    SizedBox(height: 12),
                    Text('还没有播放列表'),
                    SizedBox(height: 4),
                    Text(
                      '点击右上角 + 新建，加入语音书或音乐',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              );
            }
            return SlidableAutoCloseBehavior(
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 24),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final summary = items[index];
                  final tile = _PlaylistTile(
                    summary: summary,
                    isSelected: _selected.contains(summary.playlist.id),
                    isSelecting: _isSelecting,
                    onTap: () {
                      if (_isSelecting) {
                        _toggleSelection(summary.playlist.id);
                      } else {
                        context.push('/playlists/${summary.playlist.id}');
                      }
                    },
                    onLongPress: () => _toggleSelection(summary.playlist.id),
                    onRename: () => _showRenameDialog(context, ref, summary),
                    onDelete: () => _confirmDelete(context, ref, summary),
                  );
                  if (_isSelecting) return tile;
                  return Slidable(
                    key: ValueKey(summary.playlist.id),
                    endActionPane: ActionPane(
                      motion: const ScrollMotion(),
                      extentRatio: 0.28,
                      children: [
                        SlidableAction(
                          onPressed:
                              (_) => _confirmDelete(context, ref, summary),
                          backgroundColor: Theme.of(context).colorScheme.error,
                          foregroundColor:
                              Theme.of(context).colorScheme.onError,
                          icon: Icons.delete_outline,
                          label: '删除',
                        ),
                      ],
                    ),
                    child: tile,
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  AppBar _buildMainAppBar() {
    return AppBar(
      title: const Text('播放列表'),
      actions: [
        IconButton(
          icon: const Icon(Icons.add),
          tooltip: '新建播放列表',
          onPressed: () => _showCreateDialog(context, ref),
        ),
      ],
    );
  }

  AppBar _buildSelectionAppBar(List<PlaylistSummary> items) {
    final ids = items.map((item) => item.playlist.id).toSet();
    final selectedCount = _selected.intersection(ids).length;
    final allSelected = ids.isNotEmpty && selectedCount == ids.length;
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
          icon: const Icon(Icons.delete_outline),
          tooltip: '删除选中的播放列表',
          onPressed:
              selectedCount == 0 ? null : () => _confirmDeleteSelected(items),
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

  Future<void> _confirmDeleteSelected(List<PlaylistSummary> items) async {
    final validIds = items.map((item) => item.playlist.id).toSet();
    final ids = _selected.intersection(validIds);
    if (ids.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('删除播放列表'),
            content: Text('确定要删除选中的 ${ids.length} 个播放列表吗？\n只会删除列表本身，不会删除书籍文件。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                ),
                child: const Text('删除'),
              ),
            ],
          ),
    );
    if (confirmed != true) return;
    try {
      final db = await ref.read(dbProvider.future);
      for (final id in ids) {
        await db.deletePlaylist(id);
      }
      if (!mounted) return;
      setState(_selected.clear);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('已删除 ${ids.length} 个播放列表')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('删除失败：$e')));
    }
  }

  void _showCreateDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('新建播放列表'),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '输入播放列表名称',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _performCreate(ctx, ref, controller),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => _performCreate(ctx, ref, controller),
                child: const Text('创建'),
              ),
            ],
          ),
    );
  }

  Future<void> _performCreate(
    BuildContext ctx,
    WidgetRef ref,
    TextEditingController controller,
  ) async {
    final name = controller.text.trim();
    if (name.isEmpty) return;
    try {
      final db = await ref.read(dbProvider.future);
      await db.insertPlaylist(PlaylistsCompanion.insert(name: name));
      if (ctx.mounted) {
        Navigator.of(ctx).pop();
        ScaffoldMessenger.of(
          ctx,
        ).showSnackBar(SnackBar(content: Text('已创建播放列表"$name"')));
      }
    } catch (e) {
      if (ctx.mounted) {
        ScaffoldMessenger.of(
          ctx,
        ).showSnackBar(SnackBar(content: Text('创建失败：$e')));
      }
    }
  }

  void _showRenameDialog(
    BuildContext context,
    WidgetRef ref,
    PlaylistSummary summary,
  ) {
    final controller = TextEditingController(text: summary.playlist.name);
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
                  if (name.isEmpty || name == summary.playlist.name) {
                    Navigator.of(ctx).pop();
                    return;
                  }
                  try {
                    final db = await ref.read(dbProvider.future);
                    await db.renamePlaylist(summary.playlist.id, name);
                    if (ctx.mounted) {
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(
                        ctx,
                      ).showSnackBar(SnackBar(content: Text('已重命名为"$name"')));
                    }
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

  void _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    PlaylistSummary summary,
  ) {
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('删除播放列表'),
            content: Text(
              '确定要删除"${summary.playlist.name}"吗？\n只会删除列表本身，不会删除书籍文件。',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  try {
                    final db = await ref.read(dbProvider.future);
                    await db.deletePlaylist(summary.playlist.id);
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(const SnackBar(content: Text('已删除播放列表')));
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text('删除失败：$e')));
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

class _PlaylistTile extends StatelessWidget {
  final PlaylistSummary summary;
  final bool isSelected;
  final bool isSelecting;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  const _PlaylistTile({
    required this.summary,
    required this.isSelected,
    required this.isSelecting,
    required this.onTap,
    required this.onLongPress,
    required this.onRename,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      selected: isSelected,
      selectedTileColor: theme.colorScheme.secondary.withValues(alpha: 0.10),
      leading: CircleAvatar(
        backgroundColor:
            isSelected
                ? theme.colorScheme.secondaryContainer
                : theme.colorScheme.primaryContainer,
        child: Icon(
          isSelected ? Icons.check : Icons.queue_music,
          color:
              isSelected
                  ? theme.colorScheme.onSecondaryContainer
                  : theme.colorScheme.onPrimaryContainer,
        ),
      ),
      title: Text(
        summary.playlist.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text('${summary.itemCount} 项'),
      trailing:
          isSelecting
              ? null
              : PopupMenuButton<String>(
                onSelected: (value) {
                  switch (value) {
                    case 'rename':
                      onRename();
                      break;
                    case 'delete':
                      onDelete();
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
                          title: Text('删除'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
              ),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}
