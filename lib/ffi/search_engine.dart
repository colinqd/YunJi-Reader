import 'dart:convert';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'native_bridge.dart';

class TantivySearchEngineNative {
  final NativeFunctionTable _ffi;
  Pointer<Void>? _handle;
  // 保留供路径查询使用
  // ignore: unused_field
  String? _indexPath;
  bool _initialized = false;
  bool _disposed = false;

  TantivySearchEngineNative(this._ffi);

  Pointer<Void> get _handleOrThrow {
    if (_disposed || _handle == nullptr) {
      throw NativeException(
          'TantivySearchEngineNative has been closed or not opened');
    }
    return _handle!;
  }

  bool openIndex(String indexPath) {
    if (_disposed) {
      throw NativeException(
          'TantivySearchEngineNative has been closed');
    }
    final pathPtr = indexPath.toNativeUtf8();
    try {
      _handle = _ffi.searchOpenIndex(pathPtr);
      if (_handle == nullptr) {
        final err = _ffi.takeLastError();
        if (err != null) {
          throw NativeException(
              'Failed to open search index: $err');
        }
        return false;
      }
      _indexPath = indexPath;
      _initialized = true;
      return true;
    } finally {
      calloc.free(pathPtr);
    }
  }

  bool addDocument(Map<String, String> fields) {
    final idPtr = (fields['id'] ?? '').toNativeUtf8();
    final titlePtr = (fields['title'] ?? '').toNativeUtf8();
    final bodyPtr =
        (fields['body'] ?? fields['content'] ?? '').toNativeUtf8();
    final metaPtr = jsonEncode({
      'title': fields['title'] ?? '',
      'author': fields['author'] ?? '',
    }).toNativeUtf8();

    try {
      final code = _ffi.searchAddDocument(
          _handleOrThrow, idPtr, titlePtr, bodyPtr, metaPtr);
      _ffi.checkError(code, 'addDocument');
      return true;
    } on Exception {
      return false;
    } finally {
      calloc.free(idPtr);
      calloc.free(titlePtr);
      calloc.free(bodyPtr);
      calloc.free(metaPtr);
    }
  }

  int addDocumentsBatch(List<Map<String, String>> docs) {
    final docsJson = jsonEncode(docs);
    final docsPtr = docsJson.toNativeUtf8();
    final outCount = calloc<Int32>();

    try {
      final code = _ffi.searchAddDocumentsBatch(
          _handleOrThrow, docsPtr, outCount);
      _ffi.checkError(code, 'addDocumentsBatch');
      return outCount.value;
    } finally {
      calloc.free(docsPtr);
      calloc.free(outCount);
    }
  }

  List<Map<String, dynamic>> search(String query,
      {int limit = 20, int offset = 0}) {
    final queryPtr = query.toNativeUtf8();
    try {
      final resultPtr = _ffi.searchQuery(
          _handleOrThrow, queryPtr, limit, offset);
      if (resultPtr == nullptr) {
        _ffi.throwLastError('search: $query');
      }
      try {
        final jsonStr = resultPtr.toDartString();
        final decoded = jsonDecode(jsonStr);
        if (decoded is List) {
          return decoded.cast<Map<String, dynamic>>();
        }
        return [decoded as Map<String, dynamic>];
      } finally {
        _ffi.freeString(resultPtr);
      }
    } finally {
      calloc.free(queryPtr);
    }
  }

  bool deleteDocument(String id) {
    final idPtr = id.toNativeUtf8();
    try {
      final code =
          _ffi.searchDeleteDocument(_handleOrThrow, idPtr);
      _ffi.checkError(code, 'deleteDocument');
      return true;
    } on Exception {
      return false;
    } finally {
      calloc.free(idPtr);
    }
  }

  void compact() {
    final code = _ffi.searchCompact(_handleOrThrow);
    _ffi.checkError(code, 'compact');
  }

  bool get isInitialized =>
      _initialized && !_disposed && _handle != nullptr;

  void close() {
    if (!_disposed && _handle != nullptr) {
      _ffi.searchClose(_handle!);
      _handle = nullptr;
      _initialized = false;
      _disposed = true;
    }
  }
}