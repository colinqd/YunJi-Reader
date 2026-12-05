import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// 安装包资源
class ApkAsset {
  final String name;
  final String url;
  final int size;

  const ApkAsset({required this.name, required this.url, required this.size});
}

/// GitHub Release 更新信息
class UpdateInfo {
  final String latestVersion;
  final String tagName;
  final String releaseUrl;
  final String notes;
  final ApkAsset? apk;

  const UpdateInfo({
    required this.latestVersion,
    required this.tagName,
    required this.releaseUrl,
    required this.notes,
    required this.apk,
  });

  bool get hasApk => apk != null && apk!.url.isNotEmpty;
}

/// 基于 GitHub Release 的更新检查与安装。
class UpdateService {
  static const repository = 'colinqd/YunJi-Reader';
  static const _lastCheckKey = 'update_last_check';
  static const _autoCheckInterval = Duration(hours: 24);

  /// 当前安装版本号
  static Future<String> currentVersion() async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  }

  /// 查询最新 Release；无 Release 时返回 null。
  static Future<UpdateInfo?> fetchLatest() async {
    final response = await http.get(
      Uri.parse('https://api.github.com/repos/$repository/releases/latest'),
      headers: const {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'YunJi-Reader',
      },
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw HttpException('检查更新失败（HTTP ${response.statusCode}）');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map<String, dynamic>) return null;
    final tag = (data['tag_name'] as String?) ?? '';
    final version = tag.replaceFirst(RegExp(r'^[vV]'), '');
    if (version.isEmpty) return null;
    ApkAsset? apk;
    for (final item in (data['assets'] as List<dynamic>? ?? const [])) {
      if (item is! Map<String, dynamic>) continue;
      final name = (item['name'] as String?) ?? '';
      if (!name.toLowerCase().endsWith('.apk')) continue;
      apk = ApkAsset(
        name: name,
        url: (item['browser_download_url'] as String?) ?? '',
        size: (item['size'] as num?)?.toInt() ?? 0,
      );
      break;
    }
    return UpdateInfo(
      latestVersion: version,
      tagName: tag,
      releaseUrl: (data['html_url'] as String?) ??
          'https://github.com/$repository/releases',
      notes: (data['body'] as String?) ?? '',
      apk: apk,
    );
  }

  /// 与当前版本比较；仅比较数字段，忽略预发布后缀。
  static bool isNewer(String latest, String current) {
    final latestParts = _versionParts(latest);
    final currentParts = _versionParts(current);
    final length =
        latestParts.length > currentParts.length ? latestParts.length : currentParts.length;
    for (var i = 0; i < length; i++) {
      final a = i < latestParts.length ? latestParts[i] : 0;
      final b = i < currentParts.length ? currentParts[i] : 0;
      if (a != b) return a > b;
    }
    return false;
  }

  static List<int> _versionParts(String version) {
    return version
        .split(RegExp(r'[^0-9]'))
        .where((part) => part.isNotEmpty)
        .map((part) => int.tryParse(part) ?? 0)
        .toList();
  }

  /// 是否到达自动检查间隔
  static Future<bool> autoCheckDue() async {
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt(_lastCheckKey) ?? 0;
    return DateTime.now().millisecondsSinceEpoch - last >=
        _autoCheckInterval.inMilliseconds;
  }

  /// 记录本次检查时间
  static Future<void> markChecked() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastCheckKey, DateTime.now().millisecondsSinceEpoch);
  }

  /// 下载 APK 到缓存目录，返回文件。
  static Future<File> download(
    ApkAsset asset, {
    void Function(double progress)? onProgress,
  }) async {
    final dir = await getTemporaryDirectory();
    final fileName = asset.name.isEmpty ? 'yunji-update.apk' : asset.name;
    final file = File('${dir.path}/$fileName');
    if (await file.exists()) {
      await file.delete();
    }
    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(asset.url));
      request.headers['User-Agent'] = 'YunJi-Reader';
      final response = await client.send(request);
      if (response.statusCode != 200) {
        throw HttpException('下载安装包失败（HTTP ${response.statusCode}）');
      }
      final total = response.contentLength ?? asset.size;
      var received = 0;
      final sink = file.openWrite();
      try {
        await for (final chunk in response.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            onProgress?.call((received / total).clamp(0.0, 1.0));
          }
        }
      } finally {
        await sink.close();
      }
      return file;
    } finally {
      client.close();
    }
  }

  /// 拉起系统安装器
  static Future<void> install(File apk) async {
    final result = await OpenFilex.open(
      apk.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done) {
      throw StateError(
        result.message.isEmpty ? '无法打开安装程序' : result.message,
      );
    }
  }

  /// 打开 Release 页面下载
  static Future<void> openReleasePage(String url) async {
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) {
      throw StateError('无法打开浏览器');
    }
  }
}
