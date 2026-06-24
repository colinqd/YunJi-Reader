// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'search_result.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$SearchResultImpl _$$SearchResultImplFromJson(Map<String, dynamic> json) =>
    _$SearchResultImpl(
      bookId: json['bookId'] as String,
      title: json['title'] as String,
      author: json['author'] as String?,
      snippet: json['snippet'] as String?,
      format: $enumDecodeNullable(_$BookFormatEnumMap, json['format']) ??
          BookFormat.unknown,
      coverPath: json['coverPath'] as String?,
      pageCount: (json['pageCount'] as num?)?.toInt(),
      score: (json['score'] as num?)?.toDouble() ?? 0.0,
    );

Map<String, dynamic> _$$SearchResultImplToJson(_$SearchResultImpl instance) =>
    <String, dynamic>{
      'bookId': instance.bookId,
      'title': instance.title,
      'author': instance.author,
      'snippet': instance.snippet,
      'format': _$BookFormatEnumMap[instance.format]!,
      'coverPath': instance.coverPath,
      'pageCount': instance.pageCount,
      'score': instance.score,
    };

const _$BookFormatEnumMap = {
  BookFormat.epub: 'epub',
  BookFormat.pdf: 'pdf',
  BookFormat.mobi: 'mobi',
  BookFormat.azw3: 'azw3',
  BookFormat.txt: 'txt',
  BookFormat.fb2: 'fb2',
  BookFormat.djvu: 'djvu',
  BookFormat.comic: 'comic',
  BookFormat.docx: 'docx',
  BookFormat.markdown: 'markdown',
  BookFormat.html: 'html',
  BookFormat.image: 'image',
  BookFormat.audio: 'audio',
  BookFormat.unknown: 'unknown',
};
