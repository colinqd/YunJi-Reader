import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunji/core/reader/tts_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter_tts');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('speak submits current page and stop resets playing state', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'setLanguage') return 1;
      return 1;
    });
    final service = TtsService();
    addTearDown(service.dispose);
    service.setContent(['第一段', '第二段']);

    expect(await service.speak(), isTrue);
    expect(service.isPlaying, isTrue);
    final speakCall = calls.firstWhere((call) => call.method == 'speak');
    final arguments = speakCall.arguments;
    final text = arguments is Map ? arguments['text'] : arguments;
    expect(text, '第一段');

    await service.stop();
    expect(service.state, TtsState.stopped);
    expect(calls.last.method, 'stop');
  });

  test('unsupported Chinese reports an actionable error', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'setLanguage') return 0;
      return 1;
    });
    final service = TtsService();
    addTearDown(service.dispose);
    service.setContent(['第一段']);

    expect(await service.speak(), isFalse);
    expect(service.state, TtsState.stopped);
    expect(service.lastError, contains('不支持中文'));
  });

  test('selected voice applies engine, voice and rate without resetting language', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return 1;
    });
    final service = TtsService();
    addTearDown(service.dispose);
    service.applyPreferences(
      engine: 'com.test.engine',
      voiceName: 'voice-1',
      voiceLocale: 'zh-TW',
      rate: 0.8,
    );
    service.setContent(['第一段']);

    expect(await service.speak(), isTrue);
    expect(
      calls.where((call) => call.method == 'setLanguage'),
      isEmpty,
      reason: '选择明确音色后不应再设置语言，否则会覆盖音色语言',
    );
    expect(
      calls.firstWhere((call) => call.method == 'setEngine').arguments,
      'com.test.engine',
    );
    final voiceArgs =
        calls.firstWhere((call) => call.method == 'setVoice').arguments as Map;
    expect(voiceArgs['name'], 'voice-1');
    expect(voiceArgs['locale'], 'zh-TW');
    expect(
      calls.where((call) => call.method == 'setSpeechRate').last.arguments,
      0.8,
    );
  });

  test('changing rate while playing restarts the current paragraph', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return 1;
    });
    final service = TtsService();
    addTearDown(service.dispose);
    service.setContent(['第一段', '第二段']);

    expect(await service.speak(), isTrue);
    final speaksBefore = calls.where((call) => call.method == 'speak').length;

    await service.setRate(0.8);

    expect(service.state, TtsState.playing);
    expect(service.currentParagraphIndex, 0);
    final speaks = calls.where((call) => call.method == 'speak').toList();
    expect(speaks.length, speaksBefore + 1);
    final arguments = speaks.last.arguments;
    expect(arguments is Map ? arguments['text'] : arguments, '第一段');
    expect(
      calls.where((call) => call.method == 'setSpeechRate').last.arguments,
      0.8,
    );
  });

  test('preview ends without advancing paragraphs or turning pages', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => 1);
    final service = TtsService();
    addTearDown(service.dispose);
    var pageCompleted = false;
    service.onPageComplete = () => pageCompleted = true;
    service.setContent(['第一段', '第二段']);

    expect(await service.preview('试听文本'), isTrue);
    expect(service.isPreviewing, isTrue);

    // 模拟平台回报试听朗读完成。
    await messenger.handlePlatformMessage(
      'flutter_tts',
      const StandardMethodCodec().encodeMethodCall(const MethodCall('speak.onComplete')),
      (_) {},
    );

    expect(service.isPreviewing, isFalse);
    expect(service.state, TtsState.stopped);
    expect(service.currentParagraphIndex, 0);
    expect(pageCompleted, isFalse);
  });

  test('engine and voice lists are parsed and Chinese voices are detected', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'getEngines':
          return ['com.test.engine', 'com.other.engine'];
        case 'getDefaultEngine':
          return 'com.test.engine';
        case 'getVoices':
          return [
            {'name': '中文音色', 'locale': 'zh-CN', 'quality': 'very high'},
            {'name': 'English', 'locale': 'en-US', 'quality': 'normal', 'network_required': '1'},
          ];
      }
      return 1;
    });
    final service = TtsService();
    addTearDown(service.dispose);

    expect(await service.getEngines(), ['com.test.engine', 'com.other.engine']);
    expect(await service.getDefaultEngine(), 'com.test.engine');
    final voices = await service.getVoices();
    expect(voices, hasLength(2));
    expect(voices.first.isChinese, isTrue);
    expect(voices.first.label, '中文音色');
    expect(voices.last.isChinese, isFalse);
    expect(voices.last.networkRequired, isTrue);
  });
}
