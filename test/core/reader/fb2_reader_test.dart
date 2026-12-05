import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:yunji/core/reader/fb2_reader.dart';
import 'package:yunji/core/reader/reader_exception.dart';

void main() {
  late Directory temp;
  late String pngBase64;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('yunji-fb2-');
    pngBase64 = base64Encode(img.encodePng(img.Image(1, 1)));
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  String fb2Xml({String? body = '', bool withCover = true}) {
    final coverBlock = withCover
        ? '<coverpage><image l:href="#cover.png"/></coverpage>'
        : '';
    final binary = withCover
        ? '<binary id="cover.png" content-type="image/png">$pngBase64</binary>'
        : '';
    return '''<?xml version="1.0" encoding="utf-8"?>
<FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0" xmlns:l="http://www.w3.org/1999/xlink">
  <description>
    <title-info>
      <book-title>测试书名</book-title>
      <author><first-name>张</first-name><last-name>三</last-name></author>
      <lang>zh</lang>
      <annotation>简介文字</annotation>
      $coverBlock
    </title-info>
    <publish-info><publisher>测试出版社</publisher><isbn>123</isbn></publish-info>
  </description>
  <body>
    $body
  </body>
  $binary
</FictionBook>''';
  }

  Future<String> writeFile(String content) async {
    final file = File('${temp.path}/book.fb2');
    await file.writeAsString(content);
    return file.path;
  }

  test('解析元数据、章节与内嵌封面', () async {
    const body = '''
    <section>
      <title><p>第一章</p></title>
      <p>第一段。</p>
      <p>第二段。</p>
      <section>
        <title><p>小节</p></title>
        <p>小节内容。</p>
      </section>
    </section>
    <section>
      <title><p>第二章</p></title>
      <p>第二章内容。</p>
    </section>''';
    final path = await writeFile(fb2Xml(body: body));

    final book = await Fb2Reader.parse(path, bookId: 'b1');
    expect(book.title, '测试书名');
    expect(book.author, '张 三');
    expect(book.chapters.length, 2);
    expect(book.chapters.first.title, '第一章');
    expect(book.chapters.first.paragraphs.map((p) => p.text), [
      '第一段。',
      '第二段。',
      '小节',
      '小节内容。',
    ]);
    expect(book.toc.length, 2);
    expect(book.totalPages, greaterThanOrEqualTo(1));

    final meta = await Fb2Reader.inspect(path);
    expect(meta.publisher, '测试出版社');
    expect(meta.isbn, '123');
    expect(meta.language, 'zh');
    expect(meta.coverBytes, isNotNull);
    expect(img.decodeImage(meta.coverBytes!), isNotNull);
  });

  test('没有 body 时抛出可读异常', () async {
    final path = await writeFile(fb2Xml(body: '', withCover: false));
    expect(
      () => Fb2Reader.parse(path, bookId: 'b1'),
      throwsA(isA<ReaderFormatException>()),
    );
  });

  test('非法 XML 抛出可读异常', () async {
    final path = await writeFile('<FictionBook><body>');
    expect(
      () => Fb2Reader.parse(path, bookId: 'b1'),
      throwsA(isA<ReaderFormatException>()),
    );
  });

  test('windows-1251 编码可解析书名', () async {
    // “Тест” 的 windows-1251 字节：0xD2 0xE5 0xF1 0xF2
    final bytes = <int>[
      ...utf8.encode('<?xml version="1.0" encoding="windows-1251"?>\n'
          '<FictionBook><description><title-info><book-title>'),
      0xD2, 0xE5, 0xF1, 0xF2,
      ...utf8.encode('</book-title></title-info></description>'
          '<body><section><p>'),
      0xCF, 0xF0, 0xE8, 0xE2, 0xE5, 0xF2, // “Привет”
      ...utf8.encode('</p></section></body></FictionBook>'),
    ];
    final file = File('${temp.path}/cp1251.fb2');
    await file.writeAsBytes(bytes, flush: true);

    final book = await Fb2Reader.parse(file.path, bookId: 'b1');
    expect(book.title, 'Тест');
    expect(book.chapters.first.paragraphs.first.text, 'Привет');
  });
}
