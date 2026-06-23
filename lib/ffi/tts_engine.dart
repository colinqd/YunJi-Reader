import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';

import 'native_bridge.dart';

enum TtsState { idle, loading, ready, speaking, paused, error }

class TtsEngine {
  final NativeFunctionTable _ffi;
  Pointer<Void>? _handle;
  bool _disposed = false;
  TtsState _state = TtsState.idle;

  final Map<String,
          ({Uint8List pcm, int sampleRate, int channels, int bitDepth})>
      _cache = {};
  static const int _maxCacheEntries = 64;
  final List<String> _cacheKeys = []; // LRU 访问顺序

  TtsEngine(this._ffi);

  Pointer<Void> get _handleOrThrow {
    if (_disposed || _handle == nullptr) {
      throw NativeException(
          'TtsEngine has been closed or not initialized');
    }
    return _handle!;
  }

  Future<bool> initialize({
    String voiceId = 'zh-CN-default',
    double speed = 1.0,
    double pitch = 1.0,
  }) async {
    _state = TtsState.loading;
    try {
      final config = {
        'voiceId': voiceId,
        'speed': speed,
        'pitch': pitch,
      };
      final configPtr = jsonEncode(config).toNativeUtf8();
      try {
        _handle = _ffi.ttsInit(configPtr);
      } finally {
        calloc.free(configPtr);
      }

      if (_handle == nullptr) {
        _state = TtsState.error;
        final err = _ffi.takeLastError();
        if (err != null) {
          throw NativeException('Failed to init TTS engine: $err');
        }
        return false;
      }
      _state = TtsState.ready;
      return true;
    } on Exception {
      _state = TtsState.error;
      rethrow;
    }
  }

  List<({String id, String name, String language})>
      get availableVoices {
    final resultPtr = _ffi.ttsListVoices(_handleOrThrow);
    if (resultPtr == nullptr) {
      _ffi.throwLastError('listVoices');
    }
    try {
      final jsonStr = resultPtr.toDartString();
      final list =
          (jsonDecode(jsonStr) as List<dynamic>)
              .cast<Map<String, dynamic>>();
      return list
          .map((v) => (
                id: v['id'] as String? ?? '',
                name: v['name'] as String? ?? '',
                language: v['language'] as String? ?? '',
              ))
          .toList();
    } finally {
      _ffi.freeString(resultPtr);
    }
  }

  void updateConfig({double? speed, double? pitch}) {
    final config = <String, dynamic>{};
    if (speed != null) config['speed'] = speed;
    if (pitch != null) config['pitch'] = pitch;

    final configPtr = jsonEncode(config).toNativeUtf8();
    try {
      final code =
          _ffi.ttsUpdateConfig(_handleOrThrow, configPtr);
      _ffi.checkError(code, 'updateConfig');
    } finally {
      calloc.free(configPtr);
    }
  }

  String _computeCacheKey(String text) {
    return sha256.convert(utf8.encode(text)).toString();
  }

  ({Uint8List pcm, int sampleRate, int channels, int bitDepth})
      synthesize(String text) {
    final cacheKey = _computeCacheKey(text);
    if (_cache.containsKey(cacheKey)) {
      // LRU touch
      _cacheKeys.remove(cacheKey);
      _cacheKeys.add(cacheKey);
      final cached = _cache[cacheKey]!;
      return (
        pcm: cached.pcm,
        sampleRate: cached.sampleRate,
        channels: cached.channels,
        bitDepth: cached.bitDepth,
      );
    }

    _state = TtsState.speaking;
    final textPtr = text.toNativeUtf8();
    final outAudio = calloc<PcmAudio>();
    try {
      final code =
          _ffi.ttsSynthesize(_handleOrThrow, textPtr, outAudio);
      _ffi.checkError(code, 'synthesize');

      final audio = outAudio.ref;
      final pcmData = pcmToUint8List(audio);
      if (pcmData == null) {
        throw NativeException(
            'synthesize: failed to get PCM audio data');
      }
      _state = TtsState.ready;

      final result = (
        pcm: pcmData,
        sampleRate: audio.sampleRate,
        channels: audio.channels,
        bitDepth: audio.bitDepth,
      );
      _cache[cacheKey] = result;
      _cacheKeys.add(cacheKey);
      // LRU 容量限制
      while (_cacheKeys.length > _maxCacheEntries) {
        final evictKey = _cacheKeys.removeAt(0);
        _cache.remove(evictKey);
      }
      return result;
    } on Exception {
      _state = TtsState.error;
      rethrow;
    } finally {
      calloc.free(textPtr);
      calloc.free(outAudio);
    }
  }

  TtsState get state => _state;

  void clearCache() {
    _cache.clear();
  }

  void close() {
    if (!_disposed) {
      _cache.clear();
      _cacheKeys.clear();
      if (_handle != nullptr) {
        _ffi.ttsClose(_handle!);
        _handle = nullptr;
      }
      _state = TtsState.idle;
      _disposed = true;
    }
  }
}