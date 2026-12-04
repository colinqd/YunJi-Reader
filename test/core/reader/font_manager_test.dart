import 'package:flutter_test/flutter_test.dart';
import 'package:yunji/core/reader/font_manager.dart';

void main() {
  group('uniqueFontFamilyName', () {
    test('无冲突时保持原文件名', () {
      expect(uniqueFontFamilyName('思源宋体', const []), '思源宋体');
      expect(uniqueFontFamilyName('思源宋体', const ['其他字体']), '思源宋体');
    });

    test('重复导入按序号递增，不会覆盖已有条目', () {
      expect(uniqueFontFamilyName('思源宋体', const ['思源宋体']), '思源宋体 (2)');
      expect(
        uniqueFontFamilyName('思源宋体', const ['思源宋体', '思源宋体 (2)']),
        '思源宋体 (3)',
      );
    });

    test('跳过已被占用的序号', () {
      expect(
        uniqueFontFamilyName('A', const ['A', 'A (3)', 'A (4)']),
        'A (2)',
      );
    });
  });

  test('CustomFontInfo JSON 往返保持一致', () {
    const info = CustomFontInfo(familyName: '字体', filePath: '/data/fonts/a.ttf');
    final restored = CustomFontInfo.fromJson(info.toJson());
    expect(restored.familyName, info.familyName);
    expect(restored.filePath, info.filePath);
  });
}
