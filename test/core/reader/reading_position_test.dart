import 'package:flutter_test/flutter_test.dart';
import 'package:yunji/core/reader/reading_position.dart';

void main() {
  group('restoreFixedPage', () {
    test('优先使用单独保存的页码', () {
      expect(restoreFixedPage(pageCount: 10, progress: 0.5, savedPage: 8), 8);
    });

    test('没有保存页码时按一基比例还原且不越界', () {
      expect(restoreFixedPage(pageCount: 10, progress: 0.5), 5);
      expect(restoreFixedPage(pageCount: 10, progress: 1), 10);
      expect(restoreFixedPage(pageCount: 10, progress: 0), 1);
      expect(restoreFixedPage(pageCount: 10, progress: 2), 10);
      expect(restoreFixedPage(pageCount: 1, progress: 0.7), 1);
    });

    test('保存页码超出范围时收敛到有效页', () {
      expect(restoreFixedPage(pageCount: 5, progress: 0, savedPage: 99), 5);
    });
  });

  group('段落锚点', () {
    test('首段为最小比例、末段可达 1.0', () {
      expect(paragraphProgress(0, 100), closeTo(0.01, 1e-9));
      expect(paragraphProgress(99, 100), 1.0);
    });

    test('段落位置往返一致', () {
      for (final index in [0, 1, 49, 98, 99]) {
        final restored = restoreParagraph(paragraphProgress(index, 100), 100);
        expect(restored, index);
      }
    });

    test('空段落列表不抛异常', () {
      expect(paragraphProgress(3, 0), 0);
      expect(restoreParagraph(0.5, 0), 0);
    });
  });
}
