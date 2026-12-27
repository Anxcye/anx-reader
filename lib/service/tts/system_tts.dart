import 'dart:async';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/utils/log/common.dart';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

class SystemTts extends BaseTts {
  static final SystemTts _instance = SystemTts._internal();

  factory SystemTts() {
    return _instance;
  }

  SystemTts._internal();

  final FlutterTts flutterTts = FlutterTts();

  String? _currentVoiceText;
  static String? _prevVoiceText;

  bool restarting = false;
  int _sessionEpoch = 0;
  bool _voiceOverridden = false;
  bool _previewing = false;

  late Function getHereFunction;
  late Function getNextTextFunction;
  late Function getPrevTextFunction;

  @override
  final ValueNotifier<TtsStateEnum> ttsStateNotifier =
      ValueNotifier<TtsStateEnum>(TtsStateEnum.stopped);

  @override
  void updateTtsState(TtsStateEnum newState) {
    ttsStateNotifier.value = newState;
  }

  bool get isIOS => AnxPlatform.isIOS;
  bool get isAndroid => AnxPlatform.isAndroid;
  bool get isWindows => AnxPlatform.isWindows;
  bool get isLinux => AnxPlatform.isLinux;
  bool get isWeb => kIsWeb;

  @override
  double get volume => Prefs().ttsVolume;

  @override
  set volume(double volume) {
    Prefs().ttsVolume = volume;
    restart();
  }

  @override
  double get pitch => Prefs().ttsPitch;

  @override
  set pitch(double pitch) {
    Prefs().ttsPitch = pitch;
    restart();
  }

  @override
  double get rate => Prefs().ttsRate;

  @override
  set rate(double rate) {
    Prefs().ttsRate = rate;
    restart();
  }

  @override
  bool get isPlaying => ttsStateNotifier.value == TtsStateEnum.playing;

  @override
  String? get currentVoiceText => _currentVoiceText;

  @override
  Future<void> init(Function getCurrentText, Function getNextText,
      Function getPrevText) async {
    _sessionEpoch++;
    getHereFunction = getCurrentText;
    getNextTextFunction = getNextText;
    getPrevTextFunction = getPrevText;

    if (isLinux) {
      return;
    }

    await setAwaitOptions();

    if (isAndroid) {
      await getDefaultEngine();
      await getDefaultVoice();
    }

    flutterTts.setStartHandler(() async {
      if (_previewing || _currentVoiceText == null) return;
      final epoch = _sessionEpoch;
      updateTtsState(TtsStateEnum.playing);
      if (!isAndroid) return;
      try {
        _prevVoiceText = _currentVoiceText;
        final text = await epubPlayerKey.currentState?.ttsPrepare();
        if (epoch != _sessionEpoch) return;
        _currentVoiceText = text;
        if (text?.isNotEmpty ?? false) await flutterTts.speak(text!);
      } catch (error) {
        await _recoverPlayback(error, epoch);
      }
    });

    flutterTts.setCompletionHandler(() async {
      if (_previewing ||
          !isAndroid ||
          ttsStateNotifier.value != TtsStateEnum.playing) {
        return;
      }
      final epoch = _sessionEpoch;
      try {
        if (_currentVoiceText?.isEmpty ?? true) {
          final text = await getNextText();
          if (epoch != _sessionEpoch) return;
          _currentVoiceText = text;
          await speak();
        } else {
          await getNextText();
        }
      } catch (error) {
        await _recoverPlayback(error, epoch);
      }
    });
  }

  Future<void> _recoverPlayback(Object error, int epoch) async {
    if (epoch != _sessionEpoch) return;
    AnxLog.warning(
        'System TTS stopped after reader failure: ${error.runtimeType}');
    try {
      await stop();
    } catch (_) {
      // Keep state stopped even on a disappearing native speech plugin.
      updateTtsState(TtsStateEnum.stopped);
      _currentVoiceText = null;
    }
  }

  Future<void> setAwaitOptions() async {
    if (isLinux) {
      return;
    }
    await flutterTts.awaitSpeakCompletion(true);
    if (isAndroid) {
      await flutterTts.awaitSynthCompletion(true);
      await flutterTts.setQueueMode(1);
    }
  }

  Future<void> getDefaultEngine() async {
    var engine = await flutterTts.getDefaultEngine;
    if (engine != null) {}
  }

  Future<void> getDefaultVoice() async {
    var voice = await flutterTts.getDefaultVoice;
    if (voice != null) {}
  }

  /// Apply the voice by shortName
  Future<void> _applyVoice(String? voiceShortName) async {
    if (voiceShortName == null || voiceShortName.isEmpty) {
      return;
    }

    try {
      // Get all voices to find the matching one
      final voices = await flutterTts.getVoices;
      if (voices is List) {
        for (var voice in voices) {
          final map = Map<String, dynamic>.from(voice);
          if (map['name'] == voiceShortName) {
            // flutter_tts setVoice expects a Map with 'name' and 'locale'
            final applied = await flutterTts.setVoice({
              'name': map['name'],
              'locale': map['locale'],
            });
            if (applied != 0 && applied != false) _voiceOverridden = true;
            return;
          }
        }
      }
    } catch (e) {
      // Fallback: try to set voice directly (some platforms support this)
      // Ignore errors if voice not found
    }
  }

  Future<void> _applyPlaybackVoice() async {
    final selectedVoice = SystemTtsProvider().getSelectedVoice();
    if (selectedVoice.isNotEmpty) {
      await _applyVoice(selectedVoice);
      return;
    }
    // On a fresh install let the OS plugin choose its own default. If a voice
    // was explicitly applied (including preview), restore neutral selection
    // rather than leaking the preview voice into the reading session.
    if (!_voiceOverridden) return;
    try {
      final cleared = await flutterTts.clearVoice();
      if (cleared != 0 && cleared != false) {
        _voiceOverridden = false;
        return;
      }
    } catch (_) {
      // Some desktop plugin versions do not implement clearVoice.
    }
    try {
      final locale =
          WidgetsBinding.instance.platformDispatcher.locale.toLanguageTag();
      final changed = await flutterTts.setLanguage(locale);
      if (changed != 0 && changed != false) _voiceOverridden = false;
    } catch (_) {
      // Best-effort on platforms with no reset API; do not block narration.
    }
  }

  /// For testing a specific voice in settings (matching OnlineTts API)
  Future<void> speakWithVoice(String content, String voiceShortName) async {
    if (isLinux) {
      return;
    }
    await stop();
    await flutterTts.setVolume(volume);
    await flutterTts.setSpeechRate(rate);
    await flutterTts.setPitch(pitch);
    await _applyVoice(voiceShortName);
    _previewing = true;
    try {
      await flutterTts.speak(content);
    } finally {
      _previewing = false;
    }
  }

  @override
  Future<void> speak({String? content}) async {
    if (isLinux) return;
    final epoch = _sessionEpoch;
    try {
      await setAwaitOptions();
      if (epoch != _sessionEpoch) return;
      if (content != null) _currentVoiceText = content;
      if (_currentVoiceText == null) {
        await getHereFunction();
        if (epoch != _sessionEpoch) return;
        final text = await getNextTextFunction();
        if (epoch != _sessionEpoch) return;
        _currentVoiceText = text;
      }
      final text = _currentVoiceText;
      if (text == null || text.isEmpty) {
        await stop();
        return;
      }
      await flutterTts.setVolume(volume);
      await flutterTts.setSpeechRate(rate);
      await flutterTts.setPitch(pitch);
      await _applyPlaybackVoice();
      if (epoch != _sessionEpoch) return;
      await flutterTts.speak(text);
      if (!isAndroid &&
          epoch == _sessionEpoch &&
          ttsStateNotifier.value == TtsStateEnum.playing) {
        final nextText = await getNextTextFunction();
        if (epoch != _sessionEpoch) return;
        _currentVoiceText = nextText;
        unawaited(speak());
      }
    } catch (error) {
      await _recoverPlayback(error, epoch);
    }
  }

  @override
  Future<dynamic> stop() async {
    _sessionEpoch++;
    _currentVoiceText = null;
    updateTtsState(TtsStateEnum.stopped);
    if (isLinux) return null;
    return await _ignoreMissingPlugin(() => flutterTts.stop());
  }

  @override
  Future<void> pause() async {
    _sessionEpoch++;
    if (isLinux) {
      updateTtsState(TtsStateEnum.paused);
      return;
    }
    final result = await _ignoreMissingPlugin(() => flutterTts.stop());
    if (result == 1) {
      updateTtsState(TtsStateEnum.paused);
    }
  }

  @override
  Future<void> resume() async {
    if (isLinux) {
      return;
    }
    if (isAndroid) {
      speak(content: _prevVoiceText);
      return;
    }
    speak(content: _currentVoiceText);
  }

  @override
  Future<void> prev() => _restartFrom(getPrevTextFunction);

  @override
  Future<void> next() => _restartFrom(getNextTextFunction);

  @override
  Future<void> restart() => _restartFrom(null);

  Future<void> _restartFrom(Function? selectText) async {
    if (restarting) return;
    restarting = true;
    final epoch = _sessionEpoch + 1;
    try {
      await stop();
      if (epoch != _sessionEpoch) return;
      if (selectText != null) {
        final text = await selectText();
        if (epoch != _sessionEpoch) return;
        _currentVoiceText = text;
      }
      unawaited(speak());
    } catch (error) {
      await _recoverPlayback(error, epoch);
    } finally {
      restarting = false;
    }
  }

  @override
  Future<List<TtsVoice>> getVoices() async {
    if (isLinux) {
      return [];
    }
    try {
      dynamic voices = await flutterTts.getVoices;
      if (voices is List) {
        return voices.map((e) {
          final map = Map<String, dynamic>.from(e);
          return TtsVoice(
              shortName: map['name'] ?? '',
              name: map['name'] ?? '',
              locale: map['locale']?.replaceAll('_', '-') ?? '',
              gender: map['gender']?.toString().toLowerCase() ?? '',
              rawData: map);
        }).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  @override
  Future<void> dispose() async {
    await stop();
  }

  Future<T?> _ignoreMissingPlugin<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on MissingPluginException {
      return null;
    }
  }
}
