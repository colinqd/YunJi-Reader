import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// TTS 朗读状态
enum TtsState { stopped, playing, paused }

/// 离线 TTS 语音朗读服务
/// 封装 flutter_tts，支持逐段朗读、自动翻页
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

  TtsState get state => _state;
  int get currentParagraphIndex => _currentParagraphIndex;
  bool get isPlaying => _state == TtsState.playing;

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
    lastError = message;
    _state = TtsState.stopped;
    onStateChanged?.call(_state);
    notifyListeners();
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
    lastError = null;
    try {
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
      await _flutterTts.setSpeechRate(0.5);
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
    _state = TtsState.paused;
    onStateChanged?.call(_state);
    notifyListeners();
  }

  /// 停止
  Future<void> stop() async {
    _session++;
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
    await _flutterTts.setSpeechRate(rate);
  }

  /// 设置语言
  Future<void> setLanguage(String lang) async {
    await _flutterTts.setLanguage(lang);
  }

  @override
  void dispose() {
    _disposed = true;
    _session++;
    _flutterTts.stop();
    super.dispose();
  }
}
