import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// 自定义字体信息
class CustomFontInfo {
  final String familyName;
  final String filePath;

  const CustomFontInfo({required this.familyName, required this.filePath});

  Map<String, dynamic> toJson() => {'familyName': familyName, 'filePath': filePath};

  factory CustomFontInfo.fromJson(Map<String, dynamic> json) {
    return CustomFontInfo(
      familyName: json['familyName'] as String,
      filePath: json['filePath'] as String,
    );
  }
}

/// 生成不与现有字体冲突的家族名。
/// 同名文件重复导入时追加序号，避免选择与删除命中最旧的一条。
String uniqueFontFamilyName(
  String baseName,
  Iterable<String> existingFamilyNames,
) {
  final existing = existingFamilyNames.toSet();
  if (!existing.contains(baseName)) return baseName;
  for (var suffix = 2;; suffix++) {
    final candidate = '$baseName ($suffix)';
    if (!existing.contains(candidate)) return candidate;
  }
}

/// 字体管理服务：导入、注册、持久化自定义字体
class FontManager {
  FontManager._();
  static final FontManager instance = FontManager._();

  static const _prefsKey = 'custom_fonts_json';
  static const _fontDirName = 'fonts';

  final List<CustomFontInfo> _registeredFonts = [];
  final Uuid _uuid = const Uuid();

  List<CustomFontInfo> get registeredFonts => List.unmodifiable(_registeredFonts);

  /// 应用启动时从 SharedPreferences 恢复并重新注册所有字体
  Future<void> restoreFonts() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_prefsKey);
    if (json == null) return;

    try {
      final list = jsonDecode(json) as List<dynamic>;
      final seen = <String>{};
      for (final item in list) {
        final info = CustomFontInfo.fromJson(item as Map<String, dynamic>);
        // 历史数据可能包含同名条目，恢复时跳过重复项。
        if (!seen.add(info.familyName)) continue;
        if (await File(info.filePath).exists()) {
          await _registerFont(info.familyName, info.filePath);
          _registeredFonts.add(info);
        }
      }
    } catch (_) {}
  }

  /// 导入字体文件：复制到应用文档目录,返回家族名和路径
  Future<CustomFontInfo?> importFont(String sourcePath) async {
    final ext = p.extension(sourcePath).toLowerCase();
    if (ext != '.ttf' && ext != '.otf' && ext != '.ttc') return null;

    final docsDir = await getApplicationDocumentsDirectory();
    final fontDir = Directory(p.join(docsDir.path, _fontDirName));
    if (!await fontDir.exists()) {
      await fontDir.create(recursive: true);
    }

    final familyName = uniqueFontFamilyName(
      p.basenameWithoutExtension(sourcePath),
      _registeredFonts.map((f) => f.familyName),
    );
    final newFileName = '${_uuid.v4()}$ext';
    final destPath = p.join(fontDir.path, newFileName);

    await File(sourcePath).copy(destPath);

    await _registerFont(familyName, destPath);

    final info = CustomFontInfo(familyName: familyName, filePath: destPath);
    _registeredFonts.add(info);
    await _persist();
    return info;
  }

  /// 注册字体到 Flutter 引擎
  Future<void> _registerFont(String familyName, String fontPath) async {
    final loader = FontLoader(familyName);
    loader.addFont(File(fontPath).readAsBytes().then((b) => ByteData.view(b.buffer)));
    await loader.load();
  }

  /// 删除字体文件并从列表移除
  Future<void> deleteFont(String familyName) async {
    final index = _registeredFonts.indexWhere((f) => f.familyName == familyName);
    if (index < 0) return;

    final info = _registeredFonts[index];
    try {
      final file = File(info.filePath);
      if (await file.exists()) await file.delete();
    } catch (_) {}

    _registeredFonts.removeAt(index);
    await _persist();
    // 注意: Dart/Flutter 不支持运行时卸载已注册的字体,
    // 删除后需重启应用才能完全移除。
  }

  /// 查询是否已存在同名字体
  bool hasFont(String familyName) {
    return _registeredFonts.any((f) => f.familyName == familyName);
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final json = jsonEncode(_registeredFonts.map((f) => f.toJson()).toList());
    await prefs.setString(_prefsKey, json);
  }
}
