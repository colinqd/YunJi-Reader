import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/reader/encoding_service.dart';

/// TXT 编码选择对话框。
///
/// 用法：
/// ```dart
/// final result = await showEncodingDialog(
///   context,
///   filePath: book.filePath,
///   current: TxtEncoding.fromDbValue(book.txtEncoding),
/// );
/// if (result != null) { ... }
/// ```
Future<TxtEncoding?> showEncodingDialog(
  BuildContext context, {
  required String filePath,
  required TxtEncoding current,
}) {
  return showModalBottomSheet<TxtEncoding>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) => _EncodingSheet(
      filePath: filePath,
      current: current,
    ),
  );
}

class _EncodingSheet extends StatefulWidget {
  final String filePath;
  final TxtEncoding current;

  const _EncodingSheet({
    required this.filePath,
    required this.current,
  });

  @override
  State<_EncodingSheet> createState() => _EncodingSheetState();
}

class _EncodingSheetState extends State<_EncodingSheet> {
  late TxtEncoding _selected;
  String _preview = '';
  bool _loading = true;
  Uint8List? _bytes;
  int _previewRequest = 0;

  @override
  void initState() {
    super.initState();
    _selected = widget.current;
    _loadBytes();
  }

  Future<void> _loadBytes() async {
    try {
      _bytes = await EncodingService.readPreviewBytes(File(widget.filePath));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _preview = '（无法读取文件：$e）';
        _loading = false;
      });
      return;
    }
    if (mounted) await _refreshPreview();
  }

  Future<void> _refreshPreview() async {
    final bytes = _bytes;
    if (bytes == null) return;
    final request = ++_previewRequest;
    final encoding = _selected;
    setState(() => _loading = true);
    String text;
    try {
      text = await EncodingService.preview(bytes, encoding);
    } catch (e) {
      text = '（解码失败：$e）';
    }
    if (!mounted || request != _previewRequest) return;
    setState(() {
      _preview = text;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            // 顶部标题栏
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: theme.dividerColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Text(
                    '选择编码',
                    style: theme.textTheme.titleMedium,
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(_selected),
                    child: const Text('应用'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // 编码列表
            Expanded(
              flex: 3,
              child: ListView.builder(
                itemCount: TxtEncoding.values.length,
                itemBuilder: (context, index) {
                  final enc = TxtEncoding.values[index];
                  final isSelected = enc == _selected;
                  return ListTile(
                    leading: Icon(
                      isSelected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: isSelected ? theme.colorScheme.primary : null,
                      size: 20,
                    ),
                    title: Text(enc.displayName),
                    dense: true,
                    onTap: () {
                      setState(() => _selected = enc);
                      _refreshPreview();
                    },
                  );
                },
              ),
            ),
            const Divider(height: 1),
            // 预览区
            Expanded(
              flex: 2,
              child: Container(
                width: double.infinity,
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.3),
                padding: const EdgeInsets.all(12),
                child: _loading
                    ? const Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : SingleChildScrollView(
                        child: Text(
                          _preview.isEmpty ? '（无预览内容）' : _preview,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
