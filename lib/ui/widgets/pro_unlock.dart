import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/license/license_service.dart';
import '../../state/library_state.dart';

/// 需要 Pro 时提示解锁；已解锁直接放行。
Future<bool> ensurePro(
  BuildContext context,
  WidgetRef ref,
  String feature,
) async {
  if (ref.read(proUnlockedProvider)) return true;

  final wantsActivate = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('解锁全部功能'),
      content: Text('“$feature”属于 Pro 功能。一次购买，永久使用，本机离线校验。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('稍后'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('输入激活码'),
        ),
      ],
    ),
  );
  if (wantsActivate != true || !context.mounted) return false;
  return activatePro(context, ref);
}

/// 输入并校验激活码，成功后立即解锁。
Future<bool> activatePro(BuildContext context, WidgetRef ref) async {
  final code = await showDialog<String>(
    context: context,
    builder: (_) => const _ActivationDialog(),
  );
  if (code == null) return false;

  final prefs = await SharedPreferences.getInstance();
  await LicenseService.save(prefs, code);
  ref.read(proUnlockedProvider.notifier).state = true;
  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('激活成功，感谢支持')));
  }
  return true;
}

/// 由弹窗自身持有并释放输入控制器，避免路由退出动画期间提前 dispose。
class _ActivationDialog extends StatefulWidget {
  const _ActivationDialog();

  @override
  State<_ActivationDialog> createState() => _ActivationDialogState();
}

class _ActivationDialogState extends State<_ActivationDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!LicenseService.isValid(_controller.text)) {
      setState(() => _errorText = '激活码无效，请检查后重试');
      return;
    }
    Navigator.of(context).pop(LicenseService.normalize(_controller.text));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('输入激活码'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(
          hintText: 'YJ1-XXXXXXXXXXXX-XXXXXXXXXXXXXXXXXXXX',
          errorText: _errorText,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('激活'),
        ),
      ],
    );
  }
}
