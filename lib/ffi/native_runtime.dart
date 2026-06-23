import 'dart:ffi';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

class NativeRuntime {
  static DynamicLibrary? _lib;
  static Object? _loadError;

  const NativeRuntime();

  /// 加载原生库。失败时返回 null（不会抛异常），调用方需做优雅降级。
  static DynamicLibrary? get libOrNull {
    if (_lib != null) return _lib;
    if (_loadError != null) return null;
    try {
      if (Platform.isAndroid) {
        _lib = DynamicLibrary.open('libnative_core.so');
      } else if (Platform.isWindows) {
        _lib = DynamicLibrary.open('native_core.dll');
      } else if (Platform.isMacOS) {
        _lib = DynamicLibrary.open('libnative_core.dylib');
      } else if (Platform.isLinux) {
        _lib = DynamicLibrary.open('libnative_core.so');
      } else {
        _loadError = UnsupportedError(
            'Unsupported platform: ${Platform.operatingSystem}');
      }
    } catch (e) {
      _loadError = e;
      if (kDebugMode) {
        debugPrint('NativeRuntime: libnative_core load failed: $e');
      }
    }
    return _lib;
  }

  /// 旧接口：保留兼容性（抛错）。推荐用 [libOrNull] 配合 [isAvailable]。
  static DynamicLibrary get lib {
    final l = libOrNull;
    if (l == null) {
      throw StateError(
        'Native runtime unavailable: '
        '${_loadError ?? "unsupported platform"}. '
        'Use [libOrNull] for graceful degradation.',
      );
    }
    return l;
  }

  /// 原生库是否可用。
  static bool get isAvailable => libOrNull != null;

  /// 上一次加载失败的错误（如果可重试可清除）。
  static Object? get lastError => _loadError;

  /// 重置缓存（用于重试加载）。
  static void reset() {
    _lib = null;
    _loadError = null;
  }
}
