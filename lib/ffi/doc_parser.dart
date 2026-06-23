import 'dart:convert';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'native_bridge.dart';

enum DocumentFormat {
  txt(1),
  epub(2),
  pdf(3),
  mobi(4),
  docx(5),
  markdown(6),
  unknown(99);

  final int code;
  const DocumentFormat(this.code);

  static DocumentFormat fromCode(int code) {
    for (final fmt in DocumentFormat.values) {
      if (fmt.code == code) return fmt;
    }
    return DocumentFormat.unknown;
  }
}

class DocumentMetadata {
  final String title;
  final String? author;
  final String? publisher;
  final String? language;
  final String? isbn;
  final String? description;
  final List<int>? coverData;

  DocumentMetadata({
    required this.title,
    this.author,
    this.publisher,
    this.language,
    this.isbn,
    this.description,
    this.coverData,
  });

  factory DocumentMetadata.fromJson(Map<String, dynamic> json) {
    List<int>? cover;
    if (json['coverData'] != null) {
      final coverStr = json['coverData'] as String;
      cover = base64Decode(coverStr);
    }
    return DocumentMetadata(
      title: json['title'] as String? ?? '',
      author: json['author'] as String?,
      publisher: json['publisher'] as String?,
      language: json['language'] as String?,
      isbn: json['isbn'] as String?,
      description: json['description'] as String?,
      coverData: cover,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      if (author != null) 'author': author,
      if (publisher != null) 'publisher': publisher,
      if (language != null) 'language': language,
      if (isbn != null) 'isbn': isbn,
      if (description != null) 'description': description,
      if (coverData != null) 'coverData': base64Encode(coverData!),
    };
  }
}

class Chapter {
  final String title;
  final int level;
  final List<String> paragraphs;
  final String? anchorId;

  Chapter({
    required this.title,
    this.level = 1,
    this.paragraphs = const [],
    this.anchorId,
  });

  factory Chapter.fromJson(Map<String, dynamic> json) {
    return Chapter(
      title: json['title'] as String? ?? '',
      level: json['level'] as int? ?? 1,
      paragraphs:
          (json['paragraphs'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
              [],
      anchorId: json['anchorId'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'level': level,
      'paragraphs': paragraphs,
      if (anchorId != null) 'anchorId': anchorId,
    };
  }
}

class ImageAsset {
  final String id;
  final String? alt;
  final String base64Data;
  final String? mimeType;

  ImageAsset({
    required this.id,
    this.alt,
    required this.base64Data,
    this.mimeType,
  });

  factory ImageAsset.fromJson(Map<String, dynamic> json) {
    return ImageAsset(
      id: json['id'] as String? ?? '',
      alt: json['alt'] as String?,
      base64Data: json['base64Data'] as String? ?? '',
      mimeType: json['mimeType'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      if (alt != null) 'alt': alt,
      'base64Data': base64Data,
      if (mimeType != null) 'mimeType': mimeType,
    };
  }
}

class ParsedDocument {
  final DocumentMetadata metadata;
  final List<Chapter> chapters;
  final String? styleSheet;
  final List<ImageAsset> images;

  ParsedDocument({
    required this.metadata,
    this.chapters = const [],
    this.styleSheet,
    this.images = const [],
  });

  factory ParsedDocument.fromJson(Map<String, dynamic> json) {
    final metaJson =
        json['metadata'] as Map<String, dynamic>? ?? {};
    return ParsedDocument(
      metadata: DocumentMetadata.fromJson(metaJson),
      chapters:
          (json['chapters'] as List<dynamic>?)
              ?.map(
                  (e) => Chapter.fromJson(e as Map<String, dynamic>))
              .toList() ??
              [],
      styleSheet: json['styleSheet'] as String?,
      images:
          (json['images'] as List<dynamic>?)
              ?.map((e) =>
                  ImageAsset.fromJson(e as Map<String, dynamic>))
              .toList() ??
              [],
    );
  }

  String toJson() {
    return jsonEncode({
      'metadata': metadata.toJson(),
      'chapters': chapters.map((c) => c.toJson()).toList(),
      if (styleSheet != null) 'styleSheet': styleSheet,
      'images': images.map((i) => i.toJson()).toList(),
    });
  }
}

class DocumentParser {
  final NativeFunctionTable _ffi;
  Pointer<Void>? _handle;
  bool _disposed = false;

  DocumentParser(this._ffi);

  Pointer<Void> get _handleOrThrow {
    if (_disposed || _handle == nullptr) {
      throw NativeException('DocumentParser has been closed');
    }
    return _handle!;
  }

  void _ensureCreated() {
    if (_handle == nullptr) {
      _handle = _ffi.docCreate();
      if (_handle == nullptr) {
        _ffi.throwLastError('Failed to create DocumentParser');
      }
    }
  }

  DocumentFormat detectFormat(String path) {
    _ensureCreated();
    final pathPtr = path.toNativeUtf8();
    try {
      final code =
          _ffi.docDetectFormat(_handleOrThrow, pathPtr);
      return DocumentFormat.fromCode(code);
    } finally {
      calloc.free(pathPtr);
    }
  }

  ParsedDocument parse(String path) {
    _ensureCreated();
    final pathPtr = path.toNativeUtf8();
    try {
      final resultPtr =
          _ffi.docParse(_handleOrThrow, pathPtr);
      if (resultPtr == nullptr) {
        _ffi.throwLastError('parse: $path');
      }
      try {
        final jsonStr = resultPtr.toDartString();
        final decoded =
            jsonDecode(jsonStr) as Map<String, dynamic>;
        return ParsedDocument.fromJson(decoded);
      } finally {
        _ffi.freeString(resultPtr);
      }
    } finally {
      calloc.free(pathPtr);
    }
  }

  DocumentMetadata parseMetadataOnly(String path) {
    _ensureCreated();
    final pathPtr = path.toNativeUtf8();
    try {
      final resultPtr =
          _ffi.docMetadataOnly(_handleOrThrow, pathPtr);
      if (resultPtr == nullptr) {
        _ffi.throwLastError('parseMetadataOnly: $path');
      }
      try {
        final jsonStr = resultPtr.toDartString();
        final decoded =
            jsonDecode(jsonStr) as Map<String, dynamic>;
        return DocumentMetadata.fromJson(decoded);
      } finally {
        _ffi.freeString(resultPtr);
      }
    } finally {
      calloc.free(pathPtr);
    }
  }

  (List<int> data, String format)? extractCover(String path) {
    _ensureCreated();
    final pathPtr = path.toNativeUtf8();
    final outDataPtr = calloc<Pointer<Uint8>>();
    final outLen = calloc<Uint32>();
    final outFmtPtr = calloc<Pointer<Utf8>>();

    try {
      final code = _ffi.docExtractCover(
          _handleOrThrow, pathPtr, outDataPtr, outLen, outFmtPtr);
      _ffi.checkError(code, 'extractCover: $path');

      final dataPtr = outDataPtr.value;
      final dataLen = outLen.value;
      final fmtPtr = outFmtPtr.value;

      if (dataPtr == nullptr || dataLen == 0) return null;

      final coverData =
          dataPtr.asTypedList(dataLen).toList();
      final fmtStr =
          fmtPtr != nullptr ? fmtPtr.toDartString() : 'jpeg';

      return (coverData, fmtStr);
    } finally {
      calloc.free(pathPtr);
      calloc.free(outDataPtr);
      calloc.free(outLen);
      calloc.free(outFmtPtr);
    }
  }

  void close() {
    if (!_disposed && _handle != nullptr) {
      _ffi.docClose(_handle!);
      _handle = nullptr;
      _disposed = true;
    }
  }
}