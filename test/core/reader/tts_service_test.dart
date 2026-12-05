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
}
