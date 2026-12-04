import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:charset_converter/charset_converter.dart';
import 'package:logging/logging.dart';

final _logger = Logger('EncodingService');

/// TXT 文本编码枚举。
///
/// `auto` 表示走自动检测路径，其他值表示用户手动指定的编码。
/// 数据库中以 `name` 字符串形式存储（null 也表示 auto）。
enum TxtEncoding {
  auto('自动检测'),
  utf8('UTF-8'),
  utf8Bom('UTF-8 (BOM)'),
  gbk('GBK / GB2312'),
  gb18030('GB18030'),
  big5('Big5'),
  utf16Le('UTF-16 LE'),
  utf16Be('UTF-16 BE'),
  shiftJis('Shift_JIS'),
  eucKr('EUC-KR'),
  windows1252('Windows-1252'),
  iso88591('ISO-8859-1 (Latin-1)'),
  ascii('ASCII');

  final String displayName;
  const TxtEncoding(this.displayName);

  /// 从数据库读取的字符串还原为枚举。null 或未知值返回 [auto]。
  static TxtEncoding fromDbValue(String? v) {
    if (v == null || v.isEmpty) return TxtEncoding.auto;
    return TxtEncoding.values.firstWhere(
      (e) => e.name == v,
      orElse: () => TxtEncoding.auto,
    );
  }

  /// 用于持久化到数据库：auto 返回 null，其他返回 name。
  String? toDbValue() => this == TxtEncoding.auto ? null : name;
}

/// 编码解码服务：统一处理字节流到字符串的转换。
///
/// 把原本散落在 [TxtReader] 里的解码逻辑集中起来，便于：
/// 1. 用户手动指定编码时调用
/// 2. 预览时仅解码前 N 字节（避免大文件全量解码）
class EncodingService {
  EncodingService._();

  /// 用指定编码解码字节流。
  ///
  /// [encoding] 为 [TxtEncoding.auto] 时走自动检测（与 TxtReader 原行为一致）。
  static Future<String> decode(List<int> bytes, TxtEncoding encoding) async {
    final uint8 = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    try {
      switch (encoding) {
        case TxtEncoding.auto:
          return await _autoDetect(uint8);
        case TxtEncoding.utf8:
          return utf8.decode(uint8, allowMalformed: true);
        case TxtEncoding.utf8Bom:
          return utf8.decode(_stripBom(uint8, const [0xEF, 0xBB, 0xBF]),
              allowMalformed: true);
        case TxtEncoding.gbk:
          return await _convert('GBK', uint8);
        case TxtEncoding.gb18030:
          return await _convert('GB18030', uint8);
        case TxtEncoding.big5:
          return await _convert('Big5', uint8);
        case TxtEncoding.utf16Le:
          return _decodeUtf16Le(uint8);
        case TxtEncoding.utf16Be:
          return _decodeUtf16Be(uint8);
        case TxtEncoding.shiftJis:
          return await _convert('Shift_JIS', uint8);
        case TxtEncoding.eucKr:
          return await _convert('EUC-KR', uint8);
        case TxtEncoding.windows1252:
          return await _convert('Windows-1252', uint8);
        case TxtEncoding.iso88591:
          return latin1.decode(uint8);
        case TxtEncoding.ascii:
          return ascii.decode(uint8, allowInvalid: true);
      }
    } catch (e, st) {
      _logger.warning('Decode failed for ${encoding.name}', e, st);
      // 失败时回退到容错 UTF-8，避免完全无法显示
      return utf8.decode(uint8, allowMalformed: true);
    }
  }

  /// 只读文件前缀，避免预览大文件时整体载入内存。
  static Future<Uint8List> readPreviewBytes(File file) async {
    final handle = await file.open();
    try {
      return await handle.read(8192);
    } finally {
      await handle.close();
    }
  }

  /// 预览：仅解码前 [maxBytes] 字节，返回可能截断的字符串。
  ///
  /// 用于编码选择对话框实时预览，避免对大文件全量解码。
  static Future<String> preview(List<int> bytes, TxtEncoding encoding,
      {int maxBytes = 2048}) async {
    final slice = bytes.length > maxBytes
        ? bytes.sublist(0, maxBytes)
        : bytes;
    final text = await decode(slice, encoding);
    // 中文按字符截断到 200 字
    final runes = text.runes.toList();
    if (runes.length > 200) {
      return String.fromCharCodes(runes.sublist(0, 200));
    }
    return text;
  }

  // ==================== 自动检测 ====================

  /// 自动检测编码（移植自原 TxtReader._readWithEncoding）。
  ///
  /// 检测顺序：BOM → UTF-8 严格校验 → GBK → GB18030 → Big5 → UTF-16 LE → 回退。
  static Future<String> _autoDetect(Uint8List bytes) async {
    // 1. 检查 BOM
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      return utf8.decode(bytes.sublist(3), allowMalformed: true);
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return _decodeUtf16Le(bytes.sublist(2));
    }
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return _decodeUtf16Be(bytes.sublist(2));
    }

    // 2. 统计非 ASCII 字节比例
    int highBytes = 0;
    final sample = bytes.length > 65536 ? bytes.sublist(0, 65536) : bytes;
    for (final b in sample) {
      if (b >= 0x80) highBytes++;
    }
    final highRatio = sample.isEmpty ? 0.0 : highBytes / sample.length;

    // 3. UTF-8 严格校验
    if (_isValidUtf8(bytes)) {
      // 必须按 UTF-8 解码：String.fromCharCodes 会把每个字节当成独立码点，
      // 中文等非 ASCII 内容将变成乱码。
      return utf8.decode(bytes);
    }

    // 4. UTF-8 失败，尝试 GBK（最高优先级，中文最常见）
    if (highRatio > 0.2) {
      try {
        final content = await _convert('GBK', bytes);
        if (content.isNotEmpty) return content;
      } catch (_) {}
    }

    // 5. 尝试 GB18030（GBK 超集）
    if (highRatio > 0.2) {
      try {
        final content = await _convert('GB18030', bytes);
        if (content.isNotEmpty) return content;
      } catch (_) {}
    }

    // 6. 尝试 Big5（繁体中文）
    if (highRatio > 0.2) {
      try {
        final content = await _convert('Big5', bytes);
        if (content.isNotEmpty) return content;
      } catch (_) {}
    }

    // 7. 尝试 UTF-16 LE
    if (bytes.length % 2 == 0) {
      try {
        final result = _decodeUtf16Le(bytes);
        if (result.isNotEmpty) return result;
      } catch (_) {}
    }

    // 8. 回退：容错 UTF-8（可能乱码）
    return utf8.decode(bytes, allowMalformed: true);
  }

  static bool _isValidUtf8(List<int> bytes) {
    int i = 0;
    while (i < bytes.length) {
      final b = bytes[i];
      if (b < 0x80) {
        i++;
      } else if ((b & 0xE0) == 0xC0) {
        if (i + 1 >= bytes.length) return false;
        if ((bytes[i + 1] & 0xC0) != 0x80) return false;
        i += 2;
      } else if ((b & 0xF0) == 0xE0) {
        if (i + 2 >= bytes.length) return false;
        if ((bytes[i + 1] & 0xC0) != 0x80) return false;
        if ((bytes[i + 2] & 0xC0) != 0x80) return false;
        i += 3;
      } else if ((b & 0xF8) == 0xF0) {
        if (i + 3 >= bytes.length) return false;
        if ((bytes[i + 1] & 0xC0) != 0x80) return false;
        if ((bytes[i + 2] & 0xC0) != 0x80) return false;
        if ((bytes[i + 3] & 0xC0) != 0x80) return false;
        i += 4;
      } else {
        return false;
      }
    }
    return true;
  }

  static Uint8List _stripBom(Uint8List bytes, List<int> bom) {
    if (bytes.length >= bom.length) {
      for (int i = 0; i < bom.length; i++) {
        if (bytes[i] != bom[i]) return bytes;
      }
      return bytes.sublist(bom.length);
    }
    return bytes;
  }

  static String _decodeUtf16Le(List<int> bytes) {
    final result = StringBuffer();
    for (int i = 0; i + 1 < bytes.length; i += 2) {
      result.writeCharCode(bytes[i] | (bytes[i + 1] << 8));
    }
    return result.toString();
  }

  static String _decodeUtf16Be(List<int> bytes) {
    final result = StringBuffer();
    for (int i = 0; i + 1 < bytes.length; i += 2) {
      result.writeCharCode((bytes[i] << 8) | bytes[i + 1]);
    }
    return result.toString();
  }

  /// charset_converter 异步解码（GBK/Big5/Shift_JIS 等）
  static Future<String> _convert(String charset, Uint8List bytes) async {
    try {
      return await CharsetConverter.decode(charset, bytes);
    } catch (e) {
      _logger.warning('$charset decode failed', e);
      // 回退到 Latin-1，至少能让用户看到字节
      return latin1.decode(bytes);
    }
  }
}
