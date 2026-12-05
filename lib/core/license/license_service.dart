import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 离线激活码校验。
///
/// 激活码格式：`YJ1-<载荷>-<签名前 20 位>`，签名为
/// HMAC-SHA256(密钥, "YJ1-<载荷>") 的十六进制大写。
/// 正式发布时通过 `--dart-define=YUNJI_LICENSE_SECRET=...` 注入密钥，
/// 避免把正式密钥写入仓库。
class LicenseService {
  static const String _prefix = 'YJ1';
  static const String _secret = String.fromEnvironment(
    'YUNJI_LICENSE_SECRET',
    defaultValue: 'yunji-dev-secret-2026',
  );
  static const String storageKey = 'license_code';

  /// 规范化用户输入：去空白并转大写。
  static String normalize(String code) {
    return code.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
  }

  /// 计算载荷签名
  static String sign(String payload) {
    final digest = Hmac(sha256, utf8.encode(_secret))
        .convert(utf8.encode('$_prefix-$payload'));
    return digest.toString().substring(0, 20).toUpperCase();
  }

  /// 校验激活码是否有效。
  static bool isValid(String code) {
    final normalized = normalize(code);
    final parts = normalized.split('-');
    if (parts.length != 3 || parts[0] != _prefix) return false;
    final payload = parts[1];
    final signature = parts[2];
    if (payload.length < 4 || signature.length != 20) return false;
    final expected = sign(payload);
    // 常量时间比较，避免按字符提前返回。
    var diff = 0;
    for (var i = 0; i < expected.length; i++) {
      diff |= expected.codeUnitAt(i) ^ signature.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// 读取已保存的激活码并校验。
  static bool isUnlocked(SharedPreferences prefs) {
    final code = prefs.getString(storageKey);
    return code != null && isValid(code);
  }

  /// 保存激活码（调用前应先校验）。
  static Future<void> save(SharedPreferences prefs, String code) async {
    await prefs.setString(storageKey, normalize(code));
  }
}
