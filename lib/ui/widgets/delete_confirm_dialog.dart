import 'package:flutter/material.dart';

/// 删除确认结果。
final class DeleteConfirmResult {
  final bool deleteLocalFiles;

  const DeleteConfirmResult({required this.deleteLocalFiles});
}

/// 统一的删除确认框。
///
/// [allowDeleteFiles] 为 true 时显示“同时删除本地文件”复选框，默认不勾选。
/// 返回 null 表示取消。
Future<DeleteConfirmResult?> showDeleteConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  bool allowDeleteFiles = false,
  String confirmLabel = '删除',
}) {
  var deleteLocalFiles = false;
  return showDialog<DeleteConfirmResult>(
    context: context,
    builder:
        (ctx) => StatefulBuilder(
          builder: (ctx, setState) {
            final dangerStyle = TextStyle(
              color: Theme.of(ctx).colorScheme.error,
            );
            return AlertDialog(
              title: Text(title),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message),
                  if (allowDeleteFiles) ...[
                    const SizedBox(height: 12),
                    CheckboxListTile(
                      value: deleteLocalFiles,
                      onChanged:
                          (value) =>
                              setState(() => deleteLocalFiles = value ?? false),
                      title: Text('同时删除本地文件', style: dangerStyle),
                      subtitle: const Text('文件将从磁盘删除且不可恢复'),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      dense: true,
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed:
                      () => Navigator.of(ctx).pop(
                        DeleteConfirmResult(deleteLocalFiles: deleteLocalFiles),
                      ),
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(ctx).colorScheme.error,
                  ),
                  child: Text(confirmLabel),
                ),
              ],
            );
          },
        ),
  );
}
