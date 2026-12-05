import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// TTS 朗读状态
enum TtsState { stopped, playing, paused }

/// 系统语音引擎提供的音色
class TtsVoice {
  final String name;
  final String locale;
  final String quality;
  final bool networkRequired;

  const TtsVoice({
    required this.name,
    required this.locale,
    this.quality = '',
    this.networkRequired = false,
  });

  /// Android 插件返回的字段：name / locale / quality / network_required
  factory TtsVoice.fromMap(Map<dynamic, dynamic> map) {
    return TtsVoice(
      name: (map['name'] ?? '').toString(),
      locale: (map['locale'] ?? '').toString(),
      quality: (map['quality'] ?? '').toString(),
      networkRequired: (map['network_required'] ?? '').toString() == '1',
    );
  }

  /// 是否为中文音色
  bool get isChinese => locale.toLowerCase().startsWith('zh');

  /// 列表中展示的名称
  String get label => name.isNotEmpty ? name : (locale.isNotEmpty ? locale : '未知音色');
}

/// 离线 TTS 语音朗读服务
/// 封装 flutter_tts，支持逐段朗读、自动翻页、引擎/音色选择与试听
class TtsService extends ChangeNotifier {
  final FlutterTts _flutterTts = FlutterTts();
  TtsState _state = TtsState.stopped;

  /// 当前朗读的段落索引
  int _currentParagraphIndex = 0;

  /// 所有段落文本
  List<String> _paragraphs = [];

  /// 朗读完当前页所有段落后的回调
  VoidCallback? onPageComplete;

  /// 朗读状态变化回调
  ValueChanged<TtsState>? onStateChanged;

  /// 当前段落变化回调（用于高亮）
  ValueChanged<int>? onParagraphChanged;

  /// 最近一次启动或朗读失败的原因。
  String? lastError;

  /// 启动代次：初始化期间被停止或重新启动时，旧启动流程不得继续。
  int _session = 0;
  bool _disposed = false;

  /// 是否正在试听（试听结束不得触发翻页）
  bool _previewing = false;

  /// 试听文本，用于调整语速后即时重放
  String? _lastPreviewText;

  /// 语速调整时的重启次数；重启期间忽略旧朗读的完成/取消回调
  int _restarting = 0;

  String? _preferredEngine;
  String? _preferredVoiceName;
  String? _preferredVoiceLocale;
  double _rate = 0.5;

  /// 偏好是否尚未下发到系统引擎
  bool _configDirty = false;

  TtsState get state => _state;
  int get currentParagraphIndex => _currentParagraphIndex;
  bool get isPlaying => _state == TtsState.playing;
  bool get isPreviewing => _previewing;
  String? get preferredEngine => _preferredEngine;
  String? get preferredVoiceName => _preferredVoiceName;
  double get preferredRate => _rate;

  TtsService() {
    _setupTts();
  }

  void _setupTts() {
    _flutterTts.setStartHandler(() {
      if (_disposed || _state != TtsState.playing) return;
      _state = TtsState.playing;
      lastError = null;
      onStateChanged?.call(_state);
      notifyListeners();
    });

    _flutterTts.setCompletionHandler(() {
      if (_disposed || _state != TtsState.playing) return;
      // 语速调整会主动停止并重读当前段落，忽略旧朗读的完成事件。
      if (_restarting > 0) return;
      if (_previewing) {
        // 试听结束：不推进段落、不触发翻页。
        _previewing = false;
        _state = TtsState.stopped;
        onStateChanged?.call(_state);
        notifyListeners();
        return;
      }
      _currentParagraphIndex++;
      if (_currentParagraphIndex < _paragraphs.length) {
        _speakCurrent();
      } else {
        // 当前页所有段落朗读完毕
        _state = TtsState.stopped;
        onStateChanged?.call(_state);
        onPageComplete?.call();
        notifyListeners();
      }
    });

    _flutterTts.setCancelHandler(() {
      if (_disposed) return;
      // 语速调整时的主动停止不属于用户取消。
      if (_restarting > 0) return;
      _previewing = false;
      _state = TtsState.stopped;
      onStateChanged?.call(_state);
      notifyListeners();
    });

    _flutterTts.setErrorHandler((msg) {
      if (_disposed || _state != TtsState.playing) return;
      _fail('语音引擎错误：$msg');
    });
  }

  void _fail(String message) {
    if (_disposed) return;
    _previewing = false;
    lastError = message;
    _state = TtsState.stopped;
    onStateChanged?.call(_state);
    notifyListeners();
  }

  /// 注入朗读偏好；仅在值变化时标记待下发，避免每次朗读都重设引擎。
  void applyPreferences({
    String? engine,
    String? voiceName,
    String? voiceLocale,
    double? rate,
  }) {
    final engineValue = (engine == null || engine.isEmpty) ? null : engine;
    final nameValue = (voiceName == null || voiceName.isEmpty) ? null : voiceName;
    final localeValue = (voiceLocale == null || voiceLocale.isEmpty) ? null : voiceLocale;
    final rateValue = (rate ?? _rate).clamp(0.3, 1.0);
    final voiceChanged = nameValue != _preferredVoiceName || localeValue != _preferredVoiceLocale;
    if (engineValue != _preferredEngine || voiceChanged || rateValue != _rate) {
      _preferredEngine = engineValue;
      // 名称与语言必须同时存在才能定位音色。
      _preferredVoiceName = (nameValue == null || localeValue == null) ? null : nameValue;
      _preferredVoiceLocale = (nameValue == null || localeValue == null) ? null : localeValue;
      _rate = rateValue;
      _configDirty = true;
    }
  }

  /// 把偏好下发到系统引擎；失败时记录原因并返回 false。
  Future<bool> _applyConfig() async {
    if (!_configDirty) return true;
    _configDirty = false;
    try {
      if (_preferredEngine != null) {
        await _flutterTts.setEngine(_preferredEngine!);
      }
      if (_preferredVoiceName != null && _preferredVoiceLocale != null) {
        await _flutterTts.setVoice({
          'name': _preferredVoiceName!,
          'locale': _preferredVoiceLocale!,
        });
      }
      await _flutterTts.setSpeechRate(_rate);
      return true;
    } catch (e) {
      lastError = '应用语音设置失败：$e';
      return false;
    }
  }

  /// 读取已安装的语音引擎
  Future<List<String>> getEngines() async {
    try {
      final result = await _flutterTts.getEngines;
      if (result is List) {
        return result.whereType<String>().toList();
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// 读取系统默认引擎
  Future<String?> getDefaultEngine() async {
    try {
      final result = await _flutterTts.getDefaultEngine;
      if (result is String && result.isNotEmpty) return result;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 读取当前引擎支持的音色；部分厂商引擎会返回 null 或抛异常。
  Future<List<TtsVoice>> getVoices() async {
    try {
      final result = await _flutterTts.getVoices;
      if (result is! List) return const [];
      return result
          .whereType<Map>()
          .map(TtsVoice.fromMap)
          .where((voice) => voice.name.isNotEmpty || voice.locale.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// 设置朗读内容
  void setContent(List<String> paragraphs) {
    _paragraphs = paragraphs.where((text) => text.trim().isNotEmpty).toList();
    _currentParagraphIndex = 0;
  }

  /// 开始朗读；返回是否真正提交给系统语音引擎。
  Future<bool> speak() async {
    if (_paragraphs.isEmpty) {
      _fail('当前页没有可朗读的文字');
      return false;
    }
    final session = ++_session;
    _previewing = false;
    lastError = null;
    try {
      await _applyConfig();
      if (session != _session || _disposed) return false;
      // 已选择明确音色时不再设置语言，否则会覆盖 zh-TW 等音色。
      if (_preferredVoiceName == null) {
        var language = await _flutterTts.setLanguage('zh-CN');
        if (session != _session || _disposed) return false;
        if (language == 0) {
          language = await _flutterTts.setLanguage('zh');
          if (session != _session || _disposed) return false;
        }
        if (language == 0) {
          _fail('语音引擎不支持中文，请在系统文字转语音设置中安装中文语音数据');
          return false;
        }
      }
      await _flutterTts.setSpeechRate(_rate);
      if (session != _session || _disposed) return false;
      _currentParagraphIndex = 0;
      _state = TtsState.playing;
      notifyListeners();
      return await _speakCurrent(session);
    } catch (e) {
      if (session == _session && !_disposed) _fail('无法启动语音朗读：$e');
      return false;
    }
  }

  /// 试听指定文本：复用同一引擎配置，但结束后不推进段落、不翻页。
  Future<bool> preview(String text) async {
    _lastPreviewText = text;
    await stop();
    final session = _session;
    _previewing = true;
    lastError = null;
    try {
      await _applyConfig();
      if (session != _session || _disposed) {
        _previewing = false;
        return false;
      }
      if (_preferredVoiceName == null) {
        var language = await _flutterTts.setLanguage('zh-CN');
        if (session != _session || _disposed) {
          _previewing = false;
          return false;
        }
        if (language == 0) {
          language = await _flutterTts.setLanguage('zh');
          if (session != _session || _disposed) {
            _previewing = false;
            return false;
          }
        }
        if (language == 0) {
          _fail('语音引擎不支持中文，请在系统文字转语音设置中安装中文语音数据');
          return false;
        }
      }
      await _flutterTts.setSpeechRate(_rate);
      if (session != _session || _disposed) {
        _previewing = false;
        return false;
      }
      _state = TtsState.playing;
      onStateChanged?.call(_state);
      notifyListeners();
      final result = await _flutterTts.speak(text);
      if (session != _session || _disposed) return false;
      if (result != 1) {
        _previewing = false;
        _fail('系统语音引擎未能开始试听（返回值：$result）');
        return false;
      }
      return true;
    } catch (e) {
      _previewing = false;
      if (!_disposed) _fail('试听失败：$e');
      return false;
    }
  }

  Future<bool> _speakCurrent([int? session]) async {
    if (_disposed || (session != null && session != _session)) return false;
    if (_currentParagraphIndex >= _paragraphs.length) {
      _state = TtsState.stopped;
      onStateChanged?.call(_state);
      onPageComplete?.call();
      notifyListeners();
      return false;
    }
    onParagraphChanged?.call(_currentParagraphIndex);
    try {
      final result = await _flutterTts.speak(_paragraphs[_currentParagraphIndex]);
      if (_disposed || (session != null && session != _session)) return false;
      if (result != 1 && (session == null || session == _session)) {
        _fail('系统语音引擎未能开始朗读（返回值：$result）');
        return false;
      }
      return true;
    } catch (e) {
      if (session == null || session == _session) _fail('朗读失败：$e');
      return false;
    }
  }

  /// 暂停
  Future<void> pause() async {
    await _flutterTts.pause();
    _previewing = false;
    _state = TtsState.paused;
    onStateChanged?.call(_state);
    notifyListeners();
  }

  /// 停止
  Future<void> stop() async {
    _session++;
    _previewing = false;
    _currentParagraphIndex = 0;
    if (!_disposed && _state != TtsState.stopped) {
      _state = TtsState.stopped;
      onStateChanged?.call(_state);
      notifyListeners();
    }
    try {
      await _flutterTts.stop();
    } catch (_) {
      // 停止时的平台异常不影响界面已经回到的停止状态。
    }
  }

  /// 设置语速 (0.0 - 1.0)
  Future<void> setRate(double rate) async {
    final value = rate.clamp(0.3, 1.0);
    if ((value - _rate).abs() < 0.001) return;
    _rate = value;
    _configDirty = true;
    try {
      await _flutterTts.setSpeechRate(_rate);
    } catch (_) {
      // 语速下发失败不阻断后续重读。
    }
    if (_disposed) return;

    // 试听中：用新语速立即重放试听文本。
    if (_previewing && _lastPreviewText != null) {
      await preview(_lastPreviewText!);
      return;
    }

    // 阅读中：系统语速只对下一次朗读生效，因此停止后用新语速重读当前段落。
    if (_state != TtsState.playing) return;
    final index = _currentParagraphIndex;
    final session = ++_session;
    _restarting++;
    try {
      try {
        await _flutterTts.stop();
      } catch (_) {}
      // 等平台取消回调到达，避免它把重读后的状态改回停止。
      await Future<void>.delayed(const Duration(milliseconds: 80));
      if (_disposed || session != _session) return;
      _currentParagraphIndex = index;
      _state = TtsState.playing;
      notifyListeners();
      await _speakCurrent(session);
    } finally {
      _restarting--;
    }
  }

  /// 设置语言
  Future<void> setLanguage(String lang) async {
    await _flutterTts.setLanguage(lang);
  }

  @override
  void dispose() {
    _disposed = true;
    _session++;
    _previewing = false;
    _flutterTts.stop();
    super.dispose();
  }
}
