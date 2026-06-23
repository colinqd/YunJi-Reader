// Tests for sanitizeEpubTitle:
// - 保留主+副书名（不截断 `:` `-` `;` 之后的内容）
// - 清理元数据标记、版本号、URL、日期、书名号等污染信息
import 'package:flutter_test/flutter_test.dart';
import 'package:yunji/core/importer/importer.dart';

// Chinese book names for testing (avoid encoding issues by using Unicode escapes)
const _sanx = '三体'; // SanxBody
const _earthPast = '地球往事'; // EarthPast
const _doupo = '斗破苍穹'; // Doupo
const _pingfan = '平凡的世界'; // PingfanWorld
const _fanren = '凡人修仙传'; // FanrenXiuxian
const _zuozhe = '作者'; // author
const _deluxe = '典藏版'; // Deluxe
const _revised = '修订版'; // Revised
const _complete = '完整版'; // Complete
const _expanded = '增订版'; // Expanded
const _done = '完'; // Done
const _proofread = '校对'; // Proofread
const _full = '精校版'; // Full/Proofread version
const _bookBracketOpen = '《';
const _bookBracketClose = '》';

void main() {
  // 主+副书名保留测试
  group('sanitizeEpubTitle - keep main+subtitle', () {
    test('chinese colon keeps subtitle', () {
      expect(sanitizeEpubTitle('$_sanx：$_earthPast'), '$_sanx：$_earthPast');
      expect(sanitizeEpubTitle('$_pingfan：全本'), '$_pingfan：全本');
    });

    test('english colon keeps subtitle', () {
      expect(
        sanitizeEpubTitle("Harry Potter: Philosopher's Stone"),
        "Harry Potter: Philosopher's Stone",
      );
      expect(
        sanitizeEpubTitle('LOTR: The Fellowship of the Ring'),
        'LOTR: The Fellowship of the Ring',
      );
    });

    test('dash separator keeps subtitle', () {
      expect(sanitizeEpubTitle('$_sanx - $_earthPast'), '$_sanx - $_earthPast');
    });

    test('semicolon keeps multi titles', () {
      expect(sanitizeEpubTitle('Collection A; Collection B'), 'Collection A; Collection B');
    });
  });

  // 元数据标记清理测试
  group('sanitizeEpubTitle - remove metadata tags', () {
    test('remove [] tags', () {
      expect(sanitizeEpubTitle('$_sanx [Done] [Proofread]'), _sanx);
      expect(sanitizeEpubTitle('${_doupo}[Proofread]'), _doupo);
    });

    test('remove Chinese [] tags', () {
      expect(sanitizeEpubTitle('$_sanx【$_full】'), _sanx);
      expect(sanitizeEpubTitle('$_fanren【$_done】'), _fanren);
    });

    test('remove author tag', () {
      expect(sanitizeEpubTitle('$_sanx $_zuozhe：Liu'), _sanx);
      expect(sanitizeEpubTitle('$_sanx $_zuozhe:Liu'), _sanx);
    });

    test('remove by tag', () {
      expect(sanitizeEpubTitle('Three Body Problem by Cixin Liu'),
          'Three Body Problem');
      expect(sanitizeEpubTitle('Three Body Problem by Liu'), 'Three Body Problem');
    });
  });

  // 版本号清理测试
  group('sanitizeEpubTitle - remove version info', () {
    test('remove Chinese version', () {
      expect(sanitizeEpubTitle('$_sanx $_deluxe'), _sanx);
      expect(sanitizeEpubTitle('$_sanx $_revised'), _sanx);
      expect(sanitizeEpubTitle('$_sanx $_complete'), _sanx);
      expect(sanitizeEpubTitle('$_sanx $_expanded'), _sanx);
    });

    test('remove English version', () {
      expect(sanitizeEpubTitle('Three Body v1.0'), 'Three Body');
      expect(sanitizeEpubTitle('Three Body v2.3.1'), 'Three Body');
      expect(sanitizeEpubTitle('Three Body beta'), 'Three Body');
    });
  });

  // 综合清理测试
  group('sanitizeEpubTitle - comprehensive cleaning', () {
    test('clean all pollution but keep subtitle', () {
      expect(sanitizeEpubTitle('$_sanx：$_earthPast v1.0 $_deluxe'),
          '$_sanx：$_earthPast');
      expect(sanitizeEpubTitle('$_sanx：$_earthPast [Done] [Proofread]'),
          '$_sanx：$_earthPast');
    });

    test('remove Chinese book title brackets', () {
      expect(sanitizeEpubTitle('$_bookBracketOpen$_sanx$_bookBracketClose'), _sanx);
      expect(sanitizeEpubTitle('$_bookBracketOpen$_sanx：$_earthPast$_bookBracketClose'),
          '$_sanx：$_earthPast');
    });

    test('remove URL', () {
      expect(sanitizeEpubTitle('$_sanx www.example.com'), _sanx);
      expect(sanitizeEpubTitle('$_sanx https://example.com'), _sanx);
    });

    test('remove date', () {
      expect(sanitizeEpubTitle('$_sanx 2024-01-01'), _sanx);
      expect(sanitizeEpubTitle('$_sanx 2024_1_1'), _sanx);
    });
  });

  // 目录路径前缀清理
  group('sanitizeEpubTitle - remove directory path prefixes', () {
    test('slash separated category prefix', () {
      expect(sanitizeEpubTitle('玄幻/修真/斗破苍穹'), '斗破苍穹');
      expect(sanitizeEpubTitle('玄幻/斗破苍穹'), '斗破苍穹');
      expect(sanitizeEpubTitle('科幻/三体'), '三体');
    });

    test('backslash separated category prefix', () {
      expect(sanitizeEpubTitle(r'玄幻\修真\斗破苍穹'), '斗破苍穹');
      expect(sanitizeEpubTitle(r'玄幻\斗破苍穹'), '斗破苍穹');
    });

    test('mixed slash and backslash', () {
      expect(sanitizeEpubTitle(r'玄幻/修真\斗破苍穹'), '斗破苍穹');
    });

    test('single segment no slash', () {
      expect(sanitizeEpubTitle('斗破苍穹'), '斗破苍穹');
    });

    test('slash with subtitle preserved', () {
      // 冒号/破折号分隔的副标题应保留，但斜杠分隔的目录前缀应移除
      expect(sanitizeEpubTitle('玄幻/三体：地球往事'), '三体：地球往事');
    });
  });

  // 边界情况
  group('sanitizeEpubTitle - edge cases', () {
    test('null returns null', () {
      expect(sanitizeEpubTitle(null), isNull);
    });

    test('empty returns null', () {
      expect(sanitizeEpubTitle(''), isNull);
      expect(sanitizeEpubTitle('   '), isNull);
    });

    test('whitespace is normalized', () {
      expect(sanitizeEpubTitle('  $_sanx  '), _sanx);
    });

    test('only metadata tags falls back to original', () {
      // 全是元数据，清理后为空 -> 保留原值
      final result = sanitizeEpubTitle('【$_done】');
      expect(result, '【$_done】');
    });
  });
}
