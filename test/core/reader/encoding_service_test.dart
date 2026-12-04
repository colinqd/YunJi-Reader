import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:yunji/core/reader/encoding_service.dart';

void main() {
  Uint8List utf8Bytes(String text) => Uint8List.fromList(utf8.encode(text));

  group('自动检测', () {
    test('UTF-8 中文按字符正确解码，不产生乱码', () async {
      const text = '第一章 测试\n这是中文内容，含标点：“引号”、括号（示例）与数字 12345。';
      final decoded = await EncodingService.decode(utf8Bytes(text), TxtEncoding.auto);
      expect(decoded, text);
      expect(decoded.contains('\uFFFD'), isFalse);
      // 避免把字节当码点：中文不应出现 Latin-1 区段字符。
      expect(RegExp(r'[\u00C0-\u00FF]').hasMatch(decoded), isFalse);
    });

    test('带 BOM 的 UTF-8 去掉 BOM 后内容正确', () async {
      final bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode('中文')]);
      expect(await EncodingService.decode(bytes, TxtEncoding.auto), '中文');
    });

    test('UTF-16 LE BOM 正确解码', () async {
      final bytes = Uint8List.fromList([0xFF, 0xFE, 0x2D, 0x4E, 0x87, 0x65]);
      expect(await EncodingService.decode(bytes, TxtEncoding.auto), '中文');
    });

    test('纯 ASCII 原样返回', () async {
      const text = 'plain ascii text\nsecond line';
      expect(await EncodingService.decode(utf8Bytes(text), TxtEncoding.auto), text);
    });
  });

  group('手动指定编码', () {
    test('显式 UTF-8 与其他编码路径可用', () async {
      const text = '手动编码测试';
      expect(await EncodingService.decode(utf8Bytes(text), TxtEncoding.utf8), text);
      expect(
        await EncodingService.decode(utf8Bytes(text), TxtEncoding.utf8Bom),
        text,
      );
    });

    test('预览按字符截断且不抛异常', () async {
      final text = '中' * 500;
      final preview = await EncodingService.preview(utf8Bytes(text), TxtEncoding.auto);
      expect(preview.runes.length, 200);
    });
  });
}
