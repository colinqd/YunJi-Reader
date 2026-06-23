// Tests for the file-name based book title extraction.
// 验证 _fileNameToTitle 能正确处理分类前缀（如 "primary 777 书法类 XXXX"）。
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

// 复刻 importer.dart 中 _fileNameToTitle 的核心实现以便直接测试。
// 任何对原函数的修改必须同步更新此处。

String _fileNameToTitle(String filePath) {
  var name = p.basenameWithoutExtension(filePath);

  // 0. 识别 SAF 缓存路径产生的 "primary_XXX_书名" 格式（防御性修复）
  if (name.startsWith('primary_') || name.startsWith('secondary_') || name.startsWith('tertiary_')) {
    final parts = name.split('_').where((s) => s.isNotEmpty).toList();
    if (parts.length > 1) {
      name = parts.last;
    }
  }

  name = name.replaceAll(
    RegExp(r'\.(epub|pdf|txt|mobi|azw3|azw|fb2|rtf|doc|docx|html|htm|chm|umd)$',
        caseSensitive: false),
    '',
  );

  name = name.replaceAll(RegExp(r'\[[^\]]*\]'), ' ');
  name = name.replaceAll(RegExp(r'\([^\)]*\)'), ' ');
  name = name.replaceAll(RegExp(r'【[^】]*】'), ' ');
  name = name.replaceAll(RegExp(r'《[^》]*】|《[^》]*》'), ' ');
  name = name.replaceAll(RegExp(r'〈[^〉]*〉'), ' ');

  name = name.replaceAll(RegExp(r'作者\s*[:：]\s*[^\s]+', caseSensitive: false), ' ');
  name = name.replaceAll(RegExp(r'\bby\s+[^\s]+', caseSensitive: false), ' ');
  name = name.replaceAll(RegExp(r'【完结?】|【全】|【精校】|【校对版】',
      caseSensitive: false), ' ');
  name = name.replaceAll(RegExp(r'\[完\]|\[全本\]|\[校对\]',
      caseSensitive: false), ' ');

  name = name.replaceAll(
    RegExp(r'第\s*[0-9零一二三四五六七八九十百千万]+\s*[卷部册集篇回章节]',
        caseSensitive: false),
    ' ',
  );
  name = name.replaceAll(
    RegExp(r'\bvol\.?\s*[0-9零一二三四五六七八九十]+\b', caseSensitive: false),
    ' ',
  );
  name = name.replaceAll(
    RegExp(r'\bvolume\s*[0-9]+\b', caseSensitive: false),
    ' ',
  );

  name = name.replaceAll(
    RegExp(r'^\s*第\s*[0-9零一二三四五六七八九十百千]+\s*章\s*'),
    '',
  );
  name = name.replaceAll(
    RegExp(r'^\s*[0-9]{1,4}\s*[\.\-\_]\s*'),
    '',
  );

  name = name.replaceAll(
    RegExp(r'(修订版|增订版|典藏版|纪念版|完整版|未删减版|未删节版|精华版|'
        r'普及版|珍藏版|精装版|平装版|影印版|扫描版|高清版|超清版|'
        r'简体版|繁体版|原版|官方版|正式版|试用版|'
        r'v\s*[0-9]+(?:\.[0-9]+)*|'
        r'ver(?:sion)?\.?\s*[0-9]+(?:\.[0-9]+)*|'
        r'beta|alpha|rc\s*[0-9]*|final)',
        caseSensitive: false),
    ' ',
  );

  name = name.replaceAll(
    RegExp(r'(txt|epub|pdf|mobi|azw3|azw|fb2|umd|chm|doc|html?)\s*版?',
        caseSensitive: false),
    ' ',
  );

  name = name.replaceAll(
    RegExp(r'(分类|标签|类型|题材|风格)\s*[:：]\s*[^\s]+', caseSensitive: false),
    ' ',
  );

  name = name.replaceAll(
    RegExp(r'\b(19|20)\d{2}[-_]?\d{1,2}[-_]?\d{1,2}\b'),
    ' ',
  );
  name = name.replaceAll(
    RegExp(r'\b(19|20)\d{6,8}\b'),
    ' ',
  );
  name = name.replaceAll(
    RegExp(r'(no\.?|编号|id)\s*[:#]?\s*[0-9]+', caseSensitive: false),
    ' ',
  );

  // 分类前缀识别
  int? prefixEnd = _findClassificationPrefixEnd(name);
  if (prefixEnd != null && prefixEnd > 0 && prefixEnd < name.length) {
    name = name.substring(prefixEnd);
  }

  final separators = [
    r'\s+[-–—－_]\s+',
    r'\s*[:：]\s+',
    r'\s*[;；]\s+',
    r'\s+第\s*[0-9零一二三四五六七八九十百千]+\s*[部卷]',
    r'\s+vol\.?\s*[0-9]+',
  ];
  for (final sep in separators) {
    final match = RegExp(sep, caseSensitive: false).firstMatch(name);
    if (match != null && match.start > 0) {
      name = name.substring(0, match.start);
      break;
    }
  }

  name = name.replaceAll(RegExp(r'www\.[^\s]+', caseSensitive: false), ' ');
  name = name.replaceAll(RegExp(r'https?://[^\s]+', caseSensitive: false), ' ');
  name = name.replaceAll(RegExp(r'@\s*[^\s]+'), ' ');

  name = name.replaceAll(RegExp(r'[_]+'), ' ');
  name = name.replaceAll(RegExp(r'[\u3000]+'), ' ');
  name = name.replaceAll(RegExp(r'\s+'), ' ');
  name = name.replaceAll(
      RegExp(r'^[^\u4e00-\u9fa5a-zA-Z0-9]+|[^\u4e00-\u9fa5a-zA-Z0-9]+$'), '');

  final cleaned = name.trim();
  return cleaned.isNotEmpty ? cleaned : p.basenameWithoutExtension(filePath);
}

int? _findClassificationPrefixEnd(String input) {
  final pattern1 = RegExp(
    r'^\s*(?:primary|secondary|tertiary|quaternary|quinary|senior|junior|advanced|beginner|intermediate)'
    r'\s+\d+\s+'
    r'[\u4e00-\u9fa5]{1,8}类\s+',
    caseSensitive: false,
  );
  final m1 = pattern1.firstMatch(input);
  if (m1 != null) return m1.end;

  final pattern2 = RegExp(
    r'^\s*(?:primary|secondary|tertiary|quaternary|quinary|senior|junior|advanced|beginner|intermediate)'
    r'\s+[\u4e00-\u9fa5]{1,8}类\s+',
    caseSensitive: false,
  );
  final m2 = pattern2.firstMatch(input);
  if (m2 != null) return m2.end;

  final pattern3 = RegExp(
    r'^\s*[\u4e00-\u9fa5]{1,8}类\s+\d+\s+',
  );
  final m3 = pattern3.firstMatch(input);
  if (m3 != null) return m3.end;

  // 模式4：SAF 缓存产生的下划线分隔格式
  final pattern4 = RegExp(
    r'^\s*(?:primary|secondary|tertiary)_[^_]+(?:_[^_]+)*_',
    caseSensitive: false,
  );
  final m4 = pattern4.firstMatch(input);
  if (m4 != null) return m4.end;

  return null;
}

void main() {
  group('_fileNameToTitle - remove classification prefix', () {
    test('primary + number + class + book name', () {
      expect(_fileNameToTitle('primary 777 书法类 XXXX.pdf'), 'XXXX');
    });

    test('secondary + number + class + book name', () {
      expect(_fileNameToTitle('secondary 123 文学类 红楼梦.pdf'), '红楼梦');
    });

    test('primary + class + book name (no number)', () {
      expect(_fileNameToTitle('primary 书法类 XXXX.pdf'), 'XXXX');
    });

    test('chinese class + number + book name', () {
      expect(_fileNameToTitle('书法类 001 兰亭序.pdf'), '兰亭序');
    });

    test('plain file name without prefix', () {
      expect(_fileNameToTitle('三体.pdf'), '三体');
    });

    test('no false positive on normal title', () {
      // 普通书名不应被误伤
      expect(_fileNameToTitle('明朝那些事儿.epub'), '明朝那些事儿');
    });
  });

  group('_fileNameToTitle - SAF cache path format', () {
    test('SAF primary_Books_玄幻_三体 format', () {
      // 模拟 SAF 缓存路径: /data/.../saf_cache/primary_Books_玄幻_三体.epub
      expect(_fileNameToTitle('primary_Books_玄幻_三体.epub'), '三体');
    });

    test('SAF primary_Documents_书法类_001_兰亭序 format', () {
      expect(_fileNameToTitle('primary_Documents_书法类_001_兰亭序.pdf'), '兰亭序');
    });

    test('SAF secondary_Music_古典_高山流水 format', () {
      expect(_fileNameToTitle('secondary_Music_古典_高山流水.mp3'), '高山流水');
    });

    test('SAF primary with single segment after prefix', () {
      // primary_三体 → 只有一段，不应截断
      expect(_fileNameToTitle('primary_三体.epub'), '三体');
    });
  });
}
