import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'native_bridge.dart';

class PdfRenderer {
  final NativeFunctionTable _ffi;
  Pointer<Void>? _handle;
  bool _disposed = false;

  PdfRenderer(this._ffi);

  Pointer<Void> get _handleOrThrow {
    if (_disposed || _handle == nullptr) {
      throw NativeException('PdfRenderer has been closed');
    }
    return _handle!;
  }

  int open(String path) {
    final pathPtr = path.toNativeUtf8();
    try {
      _handle = _ffi.pdfOpen(pathPtr);
      if (_handle == nullptr) {
        _ffi.throwLastError('Failed to open PDF: $path');
      }
      return _ffi.pdfPageCount(_handle!);
    } finally {
      calloc.free(pathPtr);
    }
  }

  int get pageCount {
    return _ffi.pdfPageCount(_handleOrThrow);
  }

  ({int width, int height, Uint8List pixels}) renderPage(int page,
      {double dpi = 150}) {
    final outBitmap = calloc<BitmapInfo>();
    try {
      final code =
          _ffi.pdfRenderPage(_handleOrThrow, page, dpi, outBitmap);
      _ffi.checkError(code, 'renderPage');

      final pixels = bitmapToUint8List(outBitmap.ref);
      if (pixels == null) {
        throw NativeException('renderPage: failed to get bitmap data');
      }

      return (
        width: outBitmap.ref.width,
        height: outBitmap.ref.height,
        pixels: pixels,
      );
    } finally {
      calloc.free(outBitmap);
    }
  }

  List<Map<String, dynamic>> getPageText(int page) {
    final resultPtr = _ffi.pdfGetPageText(_handleOrThrow, page);
    if (resultPtr == nullptr) {
      _ffi.throwLastError('getPageText');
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
  }

  String getAllText() {
    final resultPtr = _ffi.pdfGetAllText(_handleOrThrow);
    if (resultPtr == nullptr) {
      _ffi.throwLastError('getAllText');
    }
    try {
      return resultPtr.toDartString();
    } finally {
      _ffi.freeString(resultPtr);
    }
  }

  void close() {
    if (!_disposed && _handle != nullptr) {
      _ffi.pdfClose(_handle!);
      _handle = nullptr;
      _disposed = true;
    }
  }
}