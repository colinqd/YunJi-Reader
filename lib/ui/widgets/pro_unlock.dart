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
  final controller = TextEditingController();
  String? errorText;
  final activated = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('输入激活码'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            hintText: 'YJ1-XXXXXXXXXXXX-XXXXXXXXXXXXXXXXXXXX',
            errorText: errorText,
          ),
          onSubmitted: (_) {
            if (LicenseService.isValid(controller.text)) {
              Navigator.pop(dialogContext, true);
            } else {
              setDialogState(() => errorText = '激活码无效，请检查后重试');
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              if (!LicenseService.isValid(controller.text)) {
                setDialogState(() => errorText = '激活码无效，请检查后重试');
                return;
              }
              Navigator.pop(dialogContext, true);
            },
            child: const Text('激活'),
          ),
        ],
      ),
    ),
  );
  if (activated != true) {
    controller.dispose();
    return false;
  }

  final prefs = await SharedPreferences.getInstance();
  await LicenseService.save(prefs, controller.text);
  controller.dispose();
  ref.read(proUnlockedProvider.notifier).state = true;
  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('激活成功，感谢支持')));
  }
  return true;
}
