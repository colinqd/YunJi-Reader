// Tests for OcrReflowService: paragraph splitting and cache roundtrip.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yunji/core/reader/ocr_reflow_service.dart';
import 'package:yunji/models/book.dart' show BookFormat;
import 'package:yunji/models/reader_content.dart';

void main() {
  group('OcrReflowService - paragraph splitting', () {
    test('empty text produces no paragraphs', () {
      final svc = OcrReflowService(recognize: _dummyRecognize);
      final result = svc.splitIntoParagraphsPublic('');
      expect(result, isEmpty);
    });

    test('whitespace-only text produces no paragraphs', () {
      final svc = OcrReflowService(recognize: _dummyRecognize);
      final result = svc.splitIntoParagraphsPublic('   \n\n  ');
      expect(result, isEmpty);
    });

    test('single block becomes one body paragraph', () {
      final svc = OcrReflowService(recognize: _dummyRecognize);
      // 使用足够长的文本，触发 body（>30 字符）的判断
      final text = '这是一个完整的段落，包含多句话。' * 4; // 56 字符
      final result = svc.splitIntoParagraphsPublic(text);
      expect(result.length, 1);
      expect(result.first.style, ParagraphStyle.body);
      expect(result.first.text, text);
    });

    test('double newline splits into multiple paragraphs', () {
      final svc = OcrReflowService(recognize: _dummyRecognize);
      const text = '第一段内容\n\n第二段内容\n\n第三段内容';
      final result = svc.splitIntoParagraphsPublic(text);
      expect(result.length, 3);
      expect(result.map((p) => p.text).toList(),
          ['第一段内容', '第二段内容', '第三段内容']);
    });

    test('short text is marked as heading2', () {
      final svc = OcrReflowService(recognize: _dummyRecognize);
      final result = svc.splitIntoParagraphsPublic('第一章');
      expect(result.length, 1);
      expect(result.first.style, ParagraphStyle.heading2);
    });

    test('long text is marked as body', () {
      final svc = OcrReflowService(recognize: _dummyRecognize);
      final longText = '这是一段非常长的正文，' * 10; // > 30 chars
      final result = svc.splitIntoParagraphsPublic(longText);
      expect(result.length, 1);
      expect(result.first.style, ParagraphStyle.body);
    });
  });

  group('OcrReflowService - cache encode/decode roundtrip', () {
    test('encode then decode preserves all fields', () {
      final svc = OcrReflowService(recognize: _dummyRecognize);
      const original = ReaderBook(
        bookId: 'book-123',
        title: '测试书名',
        author: '测试作者',
        format: BookFormat.pdf,
        chapters: [
          ReaderChapter(
            id: 'ch1',
            title: '第一章',
            paragraphs: [
              ReaderParagraph(text: '段落1', style: ParagraphStyle.body),
              ReaderParagraph(text: '段落2', style: ParagraphStyle.heading2),
            ],
            originalPageNumber: 1,
          ),
        ],
        toc: [
          ReaderTocItem(
            id: 'ch1',
            title: '第一章',
            pageNumber: 1,
            chapterIndex: 0,
          ),
        ],
        totalPages: 5,
        mode: ReaderMode.ocrReflow,
        filePath: '/path/to/book.pdf',
      );
      final json = svc.encodePublic(original);
      final decoded = svc.decodePublic(json);
      expect(decoded, isNotNull);
      expect(decoded!.bookId, original.bookId);
      expect(decoded.title, original.title);
      expect(decoded.author, original.author);
      expect(decoded.format, original.format);
      expect(decoded.chapters.length, original.chapters.length);
      expect(decoded.chapters.first.paragraphs.length, 2);
      expect(decoded.chapters.first.paragraphs.first.text, '段落1');
      expect(decoded.toc.length, 1);
      expect(decoded.totalPages, 5);
      expect(decoded.mode, ReaderMode.ocrReflow);
      expect(decoded.filePath, original.filePath);
    });

    test('decode returns null for invalid JSON', () {
      final svc = OcrReflowService(recognize: _dummyRecognize);
      final decoded = svc.decodePublic('not valid json {');
      expect(decoded, isNull);
    });
  });

  group('OcrReflowService - cache persistence', () {
    test('saves and loads from cache directory', () async {
      final tempDir =
          await Directory.systemTemp.createTemp('ocr_reflow_test_');
      final svc = OcrReflowService(
        recognize: _dummyRecognize,
        cacheDirProvider: () async => tempDir,
      );

      final filePath = p.join(tempDir.path, 'book.pdf');
      final book = ReaderBook(
        bookId: 'b1',
        title: 't',
        author: 'a',
        format: BookFormat.pdf,
        chapters: [
          const ReaderChapter(
            id: 'c1',
            title: '第一章',
            paragraphs: [ReaderParagraph(text: '内容')],
          )
        ],
        toc: const [],
        totalPages: 1,
        mode: ReaderMode.ocrReflow,
        filePath: filePath,
      );
      await svc.saveToCachePublic(filePath, book);
      final loaded = await svc.loadFromCachePublic(filePath);
      expect(loaded, isNotNull);
      expect(loaded!.bookId, 'b1');
      expect(loaded.title, 't');

      await tempDir.delete(recursive: true);
    });
  });
}

Future<({String text, double confidence})> _dummyRecognize(
    Uint8List pixels, int width, int height) async {
  return (text: '', confidence: 0.0);
}
