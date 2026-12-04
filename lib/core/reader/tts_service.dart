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

  TtsState get state => _state;
  int get currentParagraphIndex => _currentParagraphIndex;
  bool get isPlaying => _state == TtsState.playing;

  TtsService() {
    _setupTts();
  }

  void _setupTts() {
    _flutterTts.setStartHandler(() {
      _state = TtsState.playing;
      onStateChanged?.call(_state);
      notifyListeners();
    });

    _flutterTts.setCompletionHandler(() {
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

    _flutterTts.setErrorHandler((msg) {
      _state = TtsState.stopped;
      onStateChanged?.call(_state);
      notifyListeners();
    });
  }

  /// 设置朗读内容
  void setContent(List<String> paragraphs) {
    _paragraphs = paragraphs;
    _currentParagraphIndex = 0;
  }

  /// 开始朗读
  Future<void> speak() async {
    if (_paragraphs.isEmpty) return;
    await _flutterTts.setLanguage('zh-CN');
    await _flutterTts.setSpeechRate(0.5);
    _currentParagraphIndex = 0;
    _speakCurrent();
  }

  void _speakCurrent() {
    if (_currentParagraphIndex >= _paragraphs.length) {
      _state = TtsState.stopped;
      onStateChanged?.call(_state);
      onPageComplete?.call();
      notifyListeners();
      return;
    }
    onParagraphChanged?.call(_currentParagraphIndex);
    _flutterTts.speak(_paragraphs[_currentParagraphIndex]);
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
    await _flutterTts.stop();
    _state = TtsState.stopped;
    _currentParagraphIndex = 0;
    onStateChanged?.call(_state);
    notifyListeners();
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
    _flutterTts.stop();
    super.dispose();
  }
}
