import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yunji/core/reader/kindle_reader.dart';
import 'package:yunji/core/reader/reader_exception.dart';
import 'package:yunji/models/book.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('yunji-kindle-');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  test('随机字节解析抛出可读异常', () async {
    final file = File('${temp.path}/bad.mobi');
    await file.writeAsBytes(List.generate(512, (i) => i % 256), flush: true);
    expect(
      () => KindleReader.parse(
        file.path,
        bookId: 'k1',
        format: BookFormat.mobi,
        cacheDir: temp.path,
      ),
      throwsA(isA<ReaderFormatException>()),
    );
  });

  test('inspect 失败时返回空元数据而不抛异常', () async {
    final file = File('${temp.path}/bad.azw3');
    await file.writeAsBytes(List.generate(256, (i) => (i * 7) % 256), flush: true);
    final meta = await KindleReader.inspect(file.path);
    expect(meta.title, isNull);
    expect(meta.coverBytes, isNull);
  });
}
