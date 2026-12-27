import 'dart:async';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/reader_bridge/typed_reader_bridge.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/system_tts.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('system speech defaults safely and reader failures do not lock skip',
      () async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    final calls = <MethodCall>[];
    const channel = MethodChannel('flutter_tts');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'getVoices') {
        return [
          {'name': 'preview-voice', 'locale': 'en-US'}
        ];
      }
      return 1;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final tts = SystemTts();
    if (AnxPlatform.isLinux) {
      // The app intentionally disables native system speech on Linux.
      // The real platform channel scenario runs on macOS/Windows.
      return;
    }

    await tts.init(() async {}, () async => 'first', () async => 'previous');
    await tts.stop();
    calls.clear();
    await tts.speak(content: 'fresh default');
    expect(calls.any((c) => c.method == 'speak'), isTrue);
    expect(calls.any((c) => c.method == 'setVoice'), isFalse);

    await tts.speakWithVoice('preview', 'preview-voice');
    calls.clear();
    await tts.stop();
    await tts.speak(content: 'restore default');
    expect(calls.any((c) => c.method == 'clearVoice'), isTrue);
    expect(calls.any((c) => c.method == 'setVoice'), isFalse);

    Prefs().setTtsVoiceModel('system', 'preview-voice');
    calls.clear();
    await tts.speak(content: 'saved selection');
    expect(calls.any((c) => c.method == 'setVoice'), isTrue);
    expect(calls.any((c) => c.method == 'speak'), isTrue);

    var fail = true;
    await tts.init(() async {}, () async {
      if (fail) {
        throw const ReaderBridgeTimeoutException(
            'ttsNext', Duration(milliseconds: 1));
      }
      return 'next after retry';
    }, () async => 'previous');
    await tts.next();
    expect(tts.restarting, isFalse);
    expect(tts.ttsStateNotifier.value, TtsStateEnum.stopped);
    fail = false;
    calls.clear();
    await tts.next();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(tts.restarting, isFalse);
    expect(calls.any((c) => c.method == 'speak'), isTrue);

    final selecting = Completer<String>();
    final begun = Completer<void>();
    await tts.init(() async {}, () {
      begun.complete();
      return selecting.future;
    }, () async => 'previous');
    calls.clear();
    final skip = tts.next();
    await begun.future;
    await tts.stop();
    selecting.complete('stale reader text');
    await skip;
    expect(tts.restarting, isFalse);
    expect(
        calls.any(
            (c) => c.method == 'speak' && c.arguments == 'stale reader text'),
        isFalse);
    expect(tts.ttsStateNotifier.value, TtsStateEnum.stopped);
  });
}
