import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'native_bridge.dart';

class OcrEngine {
  final NativeFunctionTable _ffi;
  Pointer<Void>? _handle;
  bool _disposed = false;

  final Map<String, String> _cache = {};

  OcrEngine(this._ffi);

  Pointer<Void> get _handleOrThrow {
    if (_disposed || _handle == nullptr) {
      throw NativeException(
          'OcrEngine has been closed or not initialized');
    }
    return _handle!;
  }

  String _computeCacheKey(Uint8List pixels, int width, int height) {
    // 采样前后中三段各 16 字节 + 尺寸，避免对整张图做 SHA256
    const sampleLen = 16;
    final sample = StringBuffer()
      ..write(width)
      ..write('x')
      ..write(height)
      ..write(':');
    void appendSample(int start) {
      final end = (start + sampleLen).clamp(0, pixels.length);
      for (int i = start; i < end; i++) {
        sample.write(pixels[i].toRadixString(16).padLeft(2, '0'));
      }
    }

    appendSample(0);
    appendSample((pixels.length / 2).floor() - sampleLen ~/ 2);
    appendSample(pixels.length - sampleLen);
    return sample.toString();
  }

  bool initialize(String dataPath,
      {String languages = 'chi_sim+eng'}) {
    final pathPtr = dataPath.toNativeUtf8();
    final langPtr = languages.toNativeUtf8();
    try {
      _handle = _ffi.ocrInit(pathPtr, langPtr);
      if (_handle == nullptr) {
        final err = _ffi.takeLastError();
        if (err != null) {
          throw NativeException('Failed to init OCR engine: $err');
        }
        return false;
      }
      return true;
    } finally {
      calloc.free(pathPtr);
      calloc.free(langPtr);
    }
  }

  ({String text, double confidence}) recognize(
    Uint8List pixels,
    int width,
    int height,
  ) {
    final cacheKey = _computeCacheKey(pixels, width, height);
    if (_cache.containsKey(cacheKey)) {
      final cached =
          jsonDecode(_cache[cacheKey]!) as Map<String, dynamic>;
      return (
        text: cached['text'] as String,
        confidence: (cached['confidence'] as num).toDouble(),
      );
    }

    final bmpInfo = calloc<BitmapInfo>();
    final bitPtr = calloc<Uint8>(pixels.length);
    try {
      final bitList = bitPtr.asTypedList(pixels.length);
      bitList.setAll(0, pixels);

      bmpInfo.ref.width = width;
      bmpInfo.ref.height = height;
      bmpInfo.ref.stride = width * 4;
      bmpInfo.ref.pixelFormat = 0;
      bmpInfo.ref.dataPtr = bitPtr.address;
      bmpInfo.ref.dataLen = pixels.length;

      final resultPtr =
          _ffi.ocrRecognize(_handleOrThrow, bmpInfo, nullptr);
      if (resultPtr == nullptr) {
        _ffi.throwLastError('OCR recognize');
      }

      try {
        final jsonStr = resultPtr.toDartString();
        final decoded =
            jsonDecode(jsonStr) as Map<String, dynamic>;
        final text = decoded['text'] as String? ?? '';
        final confidence =
            (decoded['confidence'] as num?)?.toDouble() ?? 0.0;

        _cache[cacheKey] =
            jsonEncode({'text': text, 'confidence': confidence});

        return (text: text, confidence: confidence);
      } finally {
        _ffi.freeString(resultPtr);
      }
    } finally {
      calloc.free(bmpInfo);
      calloc.free(bitPtr);
    }
  }

  Stream<({int pageIndex, String text, double confidence})>
      recognizeBatch(List<(Uint8List, int, int)> images) async* {
    for (int i = 0; i < images.length; i++) {
      final (pixels, width, height) = images[i];
      try {
        final result = recognize(pixels, width, height);
        yield (
          pageIndex: i,
          text: result.text,
          confidence: result.confidence
        );
      } on Exception {
        yield (pageIndex: i, text: '', confidence: 0.0);
      }
    }
  }

  void clearCache() {
    _cache.clear();
  }

  void close() {
    if (!_disposed) {
      _cache.clear();
      if (_handle != nullptr) {
        _ffi.ocrClose(_handle!);
        _handle = nullptr;
      }
      _disposed = true;
    }
  }
}