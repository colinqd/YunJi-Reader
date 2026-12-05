import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:yunji/core/reader/comic_reader.dart';
import 'package:yunji/core/reader/reader_exception.dart';
import 'package:yunji/models/book.dart';
import 'package:yunji/models/reader_content.dart';

void main() {
  late Directory temp;
  late List<int> pngA;
  late List<int> pngB;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('yunji-comic-');
    pngA = img.encodePng(img.Image(2, 2));
    pngB = img.encodePng(img.Image(3, 3));
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  Future<String> writeZip(String name, Map<String, List<int>> entries) async {
    final archive = Archive();
    for (final entry in entries.entries) {
      archive.addFile(ArchiveFile(entry.key, entry.value.length, entry.value));
    }
    final bytes = ZipEncoder().encode(archive)!;
    final file = File('${temp.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Future<String> writeTar(String name, Map<String, List<int>> entries) async {
    final archive = Archive();
    for (final entry in entries.entries) {
      archive.addFile(ArchiveFile(entry.key, entry.value.length, entry.value));
    }
    final bytes = TarEncoder().encode(archive);
    final file = File('${temp.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  test('CBZ 按自然顺序解压并生成阅读模型', () async {
    final path = await writeZip('book.cbz', {
      'comic/page10.png': pngB,
      'comic/page2.png': pngA,
      'ComicInfo.xml': '<xml/>'.codeUnits,
    });

    final book = await ComicReader.parse(
      path,
      bookId: 'b1',
      title: '测试漫画',
      cacheDir: temp.path,
    );

    expect(book.format, BookFormat.comic);
    expect(book.mode, ReaderMode.original);
    expect(book.totalPages, 2);
    expect(book.pageImagePaths, isNotNull);
    expect(book.pageImagePaths!.length, 2);
    // page2 应排在 page10 之前
    expect(book.pageImagePaths![0], contains('00001'));
    expect(book.pageImagePaths![1], contains('00002'));
    for (final path in book.pageImagePaths!) {
      expect(File(path).existsSync(), isTrue);
    }
  });

  test('CBT 可解压', () async {
    final path = await writeTar('book.cbt', {
      '001.png': pngA,
      '002.png': pngB,
    });
    final pages = await ComicReader.ensureExtracted(
      path,
      bookId: 'b2',
      cacheDir: temp.path,
    );
    expect(pages.length, 2);
  });

  test('第二次解压命中缓存，不覆盖已解压文件', () async {
    final path = await writeZip('cache.cbz', {'1.png': pngA, '2.png': pngB});
    final first = await ComicReader.ensureExtracted(
      path,
      bookId: 'b3',
      cacheDir: temp.path,
    );
    await File(first.first).writeAsBytes('marker'.codeUnits, flush: true);

    final second = await ComicReader.ensureExtracted(
      path,
      bookId: 'b3',
      cacheDir: temp.path,
    );
    expect(second, first);
    expect(File(second.first).readAsBytesSync(), 'marker'.codeUnits);
  });

  test('inspect 返回页数与首图封面', () async {
    final path = await writeZip('inspect.cbz', {'1.png': pngA, '2.png': pngB});
    final meta = await ComicReader.inspect(path);
    expect(meta.pageCount, 2);
    expect(meta.coverBytes, isNotNull);
    expect(img.decodeImage(meta.coverBytes!), isNotNull);
  });

  test('空包（无图片）抛出可读异常', () async {
    final path = await writeZip('empty.cbz', {'readme.txt': 'hi'.codeUnits});
    expect(
      () => ComicReader.ensureExtracted(path, bookId: 'b4', cacheDir: temp.path),
      throwsA(isA<ReaderFormatException>().having(
        (e) => e.message,
        'message',
        contains('未找到可阅读的图片'),
      )),
    );
  });

  test('损坏文件抛出可读异常', () async {
    final file = File('${temp.path}/broken.cbr');
    await file.writeAsBytes(List.generate(256, (i) => i % 256), flush: true);
    expect(
      () => ComicReader.ensureExtracted(file.path, bookId: 'b5', cacheDir: temp.path),
      throwsA(isA<ReaderFormatException>()),
    );
  });

  test('自然排序 page2 < page10', () {
    expect(ComicReader.naturalCompare('page2.png', 'page10.png'), lessThan(0));
    expect(ComicReader.naturalCompare('page10.png', 'page2.png'), greaterThan(0));
    expect(ComicReader.naturalCompare('a.png', 'a.png'), 0);
  });
}
