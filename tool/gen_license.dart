import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// 离线激活码生成工具（仅开发者本地使用）。
///
/// 用法：
///   dart run tool/gen_license.dart --count 5
///   dart run tool/gen_license.dart --secret 你的正式密钥 --count 10
///
/// 正式发布用户包时，需用同一密钥构建：
///   flutter build apk --release --dart-define=YUNJI_LICENSE_SECRET=你的正式密钥
const _prefix = 'YJ1';
const _devSecret = 'yunji-dev-secret-2026';
const _alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

void main(List<String> args) {
  var secret = _devSecret;
  var count = 1;
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--secret' && i + 1 < args.length) {
      secret = args[++i];
    } else if (args[i] == '--count' && i + 1 < args.length) {
      count = int.tryParse(args[++i]) ?? 1;
    }
  }
  if (secret == _devSecret) {
    print('提示：当前使用开发密钥，生成的激活码只适用于调试包。');
  }
  final random = Random.secure();
  for (var i = 0; i < count; i++) {
    final payload = List.generate(
      12,
      (_) => _alphabet[random.nextInt(_alphabet.length)],
    ).join();
    final signature = Hmac(sha256, utf8.encode(secret))
        .convert(utf8.encode('$_prefix-$payload'))
        .toString()
        .substring(0, 20)
        .toUpperCase();
    print('$_prefix-$payload-$signature');
  }
}
