import 'dart:async';
import 'dart:collection';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:anx_reader/service/tts/tts_playback_coordinator.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:anx_reader/service/tts/tts_text_source.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/platform_utils.dart';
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

  TtsPlaybackCoordinator? _coordinator;
  TtsSentenceUnit? _currentUnit;
  TtsSentenceUnit? _prevUnit;
  TtsCursor? _androidPrefetchCursor;
  final Queue<TtsSentenceUnit> _queuedAndroidUnits = Queue<TtsSentenceUnit>();

  String? _currentVoiceText;
  static String? _prevVoiceText;

  bool restarting = false;
  int _sessionEpoch = 0;
  int _activeBookGeneration = -1;
  int _activeSessionGeneration = -1;
  bool _voiceOverridden = false;
  bool _previewing = false;
  bool _handlersRegistered = false;

  Function? getHereFunction;
  Function? getNextTextFunction;
  Function? getPrevTextFunction;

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
    _coordinator = null;
    _clearCoordinatorQueue();
    getHereFunction = getCurrentText;
    getNextTextFunction = getNextText;
    getPrevTextFunction = getPrevText;
    await _setupPlugin();
  }

  @override
  Future<void> initCoordinator(TtsPlaybackCoordinator coordinator) async {
    _sessionEpoch++;
    _coordinator = coordinator;
    _clearCoordinatorQueue();
    getHereFunction = null;
    getNextTextFunction = null;
    getPrevTextFunction = null;
    await _setupPlugin();
  }

  void _clearCoordinatorQueue() {
    _queuedAndroidUnits.clear();
    _androidPrefetchCursor = null;
    _currentUnit = null;
    _prevUnit = null;
    _currentVoiceText = null;
    _activeBookGeneration = -1;
    _activeSessionGeneration = -1;
  }

  Future<void> _setupPlugin() async {
    if (isLinux) return;

    await setAwaitOptions();
    if (isAndroid) {
      await getDefaultEngine();
      await getDefaultVoice();
    }
    _registerHandlers();
  }

  void _registerHandlers() {
    if (_handlersRegistered) return;
    _handlersRegistered = true;

    flutterTts.setStartHandler(() async {
      if (_previewing) return;
      final epoch = _sessionEpoch;
      final coordinator = _coordinator;
      if (coordinator == null) {
        if (_currentVoiceText == null) return;
        updateTtsState(TtsStateEnum.playing);
        return;
      }

      if (!isAndroid) {
        if (_currentVoiceText != null) {
          updateTtsState(TtsStateEnum.playing);
        }
        return;
      }

      try {
        final bookGen = _activeBookGeneration;
        final sessionGen = _activeSessionGeneration;
        if (coordinator.bookGeneration != bookGen ||
            coordinator.sessionGeneration != sessionGen) {
          return;
        }
        if (_queuedAndroidUnits.isNotEmpty) {
          final started = _queuedAndroidUnits.removeFirst();
          _prevUnit = _currentUnit;
          _prevVoiceText = _currentVoiceText;
          _currentUnit = started;
          _currentVoiceText = started.text;
          updateTtsState(TtsStateEnum.playing);
          await coordinator.onUnitStarted(
            started,
            syncCursor: true,
            expectedBookGeneration: bookGen,
            expectedSessionGeneration: sessionGen,
          );
        }

        if (epoch != _sessionEpoch ||
            coordinator.bookGeneration != bookGen ||
            coordinator.sessionGeneration != sessionGen ||
            ttsStateNotifier.value != TtsStateEnum.playing) {
          return;
        }
        await _queueNextAndroidUnit(
          coordinator,
          epoch,
          bookGen: bookGen,
          sessionGen: sessionGen,
        );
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
      final coordinator = _coordinator;
      try {
        if (coordinator != null) {
          final bookGen = _activeBookGeneration;
          final sessionGen = _activeSessionGeneration;
          if (coordinator.bookGeneration != bookGen ||
              coordinator.sessionGeneration != sessionGen) {
            return;
          }
          if (_queuedAndroidUnits.isEmpty) {
            final next = await coordinator.advance(
              notifyUnitStarted: false,
              expectedBookGeneration: bookGen,
              expectedSessionGeneration: sessionGen,
            );
            if (epoch != _sessionEpoch ||
                coordinator.bookGeneration != bookGen ||
                coordinator.sessionGeneration != sessionGen) {
              return;
            }
            if (next == null || next.text.isEmpty) {
              await stop();
              return;
            }
            _queuedAndroidUnits.addLast(next);
            _androidPrefetchCursor = TtsCursor(
              spineIndex: next.spineIndex,
              sentenceIndex: next.sentenceIndex,
              cfi: next.cfi,
              chapterTitle: next.chapterTitle,
            );
            await flutterTts.speak(next.text);
          }
          return;
        }

        final getNext = getNextTextFunction;
        if (getNext == null) return;
        final text = await getNext();
        if (epoch != _sessionEpoch) return;
        final nextText = text?.toString() ?? '';
        if (nextText.isEmpty) {
          await stop();
          return;
        }
        _currentVoiceText = nextText;
        await flutterTts.speak(nextText);
      } catch (error) {
        await _recoverPlayback(error, epoch);
      }
    });
  }

  Future<void> _queueNextAndroidUnit(
    TtsPlaybackCoordinator coordinator,
    int epoch, {
    required int bookGen,
    required int sessionGen,
  }) async {
    final prefetchCursor =
        _androidPrefetchCursor ??= coordinator.createPrefetchCursor();
    if (prefetchCursor == null) return;

    final nextUnits = await coordinator.peekNextFrom(
      prefetchCursor,
      1,
      includeCurrent: false,
      expectedBookGeneration: bookGen,
      expectedSessionGeneration: sessionGen,
    );
    if (epoch != _sessionEpoch ||
        coordinator.bookGeneration != bookGen ||
        coordinator.sessionGeneration != sessionGen ||
        ttsStateNotifier.value != TtsStateEnum.playing) {
      return;
    }
    if (nextUnits.isEmpty) return;

    final nextUnit = nextUnits.first;
    _queuedAndroidUnits.addLast(nextUnit);
    await flutterTts.speak(nextUnit.text);
  }

  Future<void> _recoverPlayback(Object error, int epoch) async {
    if (epoch != _sessionEpoch) return;
    AnxLog.warning(
      'System TTS stopped after reader failure: ${error.runtimeType}',
    );
    try {
      await stop();
    } catch (_) {
      // Keep state stopped even on a disappearing native speech plugin.
      updateTtsState(TtsStateEnum.stopped);
      _currentVoiceText = null;
    }
  }

  Future<void> setAwaitOptions() async {
    if (isLinux) return;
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

  /// Apply the voice by shortName.
  Future<void> _applyVoice(String? voiceShortName) async {
    if (voiceShortName == null || voiceShortName.isEmpty) return;

    try {
      final voices = await flutterTts.getVoices;
      if (voices is List) {
        for (var voice in voices) {
          final map = Map<String, dynamic>.from(voice);
          if (map['name'] == voiceShortName) {
            final applied = await flutterTts.setVoice({
              'name': map['name'],
              'locale': map['locale'],
            });
            if (applied != 0 && applied != false) _voiceOverridden = true;
            return;
          }
        }
      }
    } catch (_) {
      // Ignore errors if voice not found.
    }
  }

  Future<void> _applyPlaybackVoice() async {
    final selectedVoice = SystemTtsProvider().getSelectedVoice();
    if (selectedVoice.isNotEmpty) {
      await _applyVoice(selectedVoice);
      return;
    }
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

  /// For testing a specific voice in settings (matching OnlineTts API).
  Future<void> speakWithVoice(String content, String voiceShortName) async {
    if (isLinux) return;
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

  Future<TtsSentenceUnit?> _resolveInitialUnit(
    TtsPlaybackCoordinator coordinator, {
    required bool syncToCurrent,
  }) async {
    if (syncToCurrent || coordinator.playbackCursor == null) {
      return await coordinator.start();
    }
    if (_currentUnit != null &&
        _activeBookGeneration == coordinator.bookGeneration &&
        _activeSessionGeneration == coordinator.sessionGeneration) {
      return _currentUnit;
    }
    return await coordinator.ensureCurrent();
  }

  Future<String?> _resolveLegacyInitialText() async {
    if (_currentVoiceText != null) return _currentVoiceText;
    final getHere = getHereFunction;
    final getNext = getNextTextFunction;
    if (getHere == null || getNext == null) return null;
    await getHere();
    final raw = await getNext();
    return raw?.toString();
  }

  @override
  Future<void> speak({String? content, bool syncToCurrent = true}) async {
    if (isLinux) return;
    final epoch = _sessionEpoch;
    try {
      await setAwaitOptions();
      if (epoch != _sessionEpoch) return;

      final coordinator = _coordinator;
      if (coordinator != null) {
        if (content != null && content.isNotEmpty) {
          await flutterTts.setVolume(volume);
          await flutterTts.setSpeechRate(rate);
          await flutterTts.setPitch(pitch);
          await _applyPlaybackVoice();
          if (epoch != _sessionEpoch) return;
          _currentVoiceText = content;
          await flutterTts.speak(content);
          return;
        }

        final bookGen = coordinator.bookGeneration;
        var unit = await _resolveInitialUnit(
          coordinator,
          syncToCurrent: syncToCurrent,
        );
        if (epoch != _sessionEpoch ||
            !identical(_coordinator, coordinator) ||
            coordinator.bookGeneration != bookGen) {
          return;
        }
        if (unit == null || unit.text.isEmpty) {
          await stop();
          return;
        }
        final sessionGen = coordinator.sessionGeneration;
        _activeBookGeneration = bookGen;
        _activeSessionGeneration = sessionGen;

        if (isAndroid) {
          _queuedAndroidUnits
            ..clear()
            ..addLast(unit);
          _androidPrefetchCursor = TtsCursor(
            spineIndex: unit.spineIndex,
            sentenceIndex: unit.sentenceIndex,
            cfi: unit.cfi,
            chapterTitle: unit.chapterTitle,
          );
          _currentUnit = unit;
          _currentVoiceText = unit.text;
          await flutterTts.setVolume(volume);
          await flutterTts.setSpeechRate(rate);
          await flutterTts.setPitch(pitch);
          await _applyPlaybackVoice();
          if (epoch != _sessionEpoch ||
              coordinator.bookGeneration != bookGen ||
              coordinator.sessionGeneration != sessionGen) {
            return;
          }
          await flutterTts.speak(unit.text);
          return;
        }

        // Non-Android (iOS / macOS / Windows): iterative loop avoids unbounded
        // async recursion into speak() across long books.
        do {
          if (unit == null || unit.text.isEmpty) {
            await stop();
            return;
          }
          _prevUnit = _currentUnit;
          _prevVoiceText = _currentVoiceText;
          _currentUnit = unit;
          _currentVoiceText = unit.text;

          await coordinator.onUnitStarted(
            unit,
            expectedBookGeneration: bookGen,
            expectedSessionGeneration: sessionGen,
          );
          if (epoch != _sessionEpoch ||
              coordinator.bookGeneration != bookGen ||
              coordinator.sessionGeneration != sessionGen) {
            return;
          }

          await flutterTts.setVolume(volume);
          await flutterTts.setSpeechRate(rate);
          await flutterTts.setPitch(pitch);
          await _applyPlaybackVoice();
          if (epoch != _sessionEpoch ||
              coordinator.bookGeneration != bookGen ||
              coordinator.sessionGeneration != sessionGen) {
            return;
          }

          await flutterTts.speak(unit.text);
          if (epoch != _sessionEpoch ||
              coordinator.bookGeneration != bookGen ||
              coordinator.sessionGeneration != sessionGen ||
              ttsStateNotifier.value != TtsStateEnum.playing) {
            return;
          }

          unit = await coordinator.advance(
            notifyUnitStarted: false,
            expectedBookGeneration: bookGen,
            expectedSessionGeneration: sessionGen,
          );
        } while (epoch == _sessionEpoch &&
            coordinator.bookGeneration == bookGen &&
            coordinator.sessionGeneration == sessionGen &&
            ttsStateNotifier.value == TtsStateEnum.playing);
        return;
      }

      // Legacy callback path (kept for backwards-compatibility / tests).
      var pendingContent = content;
      do {
        String? text;
        if (pendingContent != null) {
          text = pendingContent;
          pendingContent = null;
        } else {
          text = await _resolveLegacyInitialText();
          if (epoch != _sessionEpoch) return;
        }
        _currentVoiceText = text;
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
        if (isAndroid ||
            epoch != _sessionEpoch ||
            ttsStateNotifier.value != TtsStateEnum.playing) {
          return;
        }

        final getNext = getNextTextFunction;
        if (getNext == null) return;
        final nextRaw = await getNext();
        if (epoch != _sessionEpoch) return;
        _currentVoiceText = nextRaw?.toString();
      } while (epoch == _sessionEpoch &&
          ttsStateNotifier.value == TtsStateEnum.playing);
    } catch (error) {
      await _recoverPlayback(error, epoch);
    }
  }

  @override
  Future<dynamic> stop() async {
    _sessionEpoch++;
    _queuedAndroidUnits.clear();
    _androidPrefetchCursor = null;
    _currentUnit = null;
    _prevUnit = null;
    _currentVoiceText = null;
    updateTtsState(TtsStateEnum.stopped);
    if (isLinux) return null;
    return await _ignoreMissingPlugin(() => flutterTts.stop());
  }

  @override
  Future<void> pause() async {
    _sessionEpoch++;
    _queuedAndroidUnits.clear();
    _androidPrefetchCursor = null;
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
    if (isLinux) return;
    if (_coordinator != null) {
      _currentUnit ??= _prevUnit;
      updateTtsState(TtsStateEnum.playing);
      await speak(syncToCurrent: false);
      return;
    }
    if (isAndroid) {
      await speak(content: _prevVoiceText);
      return;
    }
    await speak(content: _currentVoiceText);
  }

  @override
  Future<void> prev() => _restartCoordinator(
        (c) => c.retreat(),
        legacySelect: getPrevTextFunction,
      );

  @override
  Future<void> next() => _restartCoordinator(
        (c) => c.advance(),
        legacySelect: getNextTextFunction,
      );

  @override
  Future<void> prevSection() => _restartCoordinator(
        (c) => c.jumpToSection(-1),
        legacySelect: getPrevTextFunction,
      );

  @override
  Future<void> nextSection() => _restartCoordinator(
        (c) => c.jumpToSection(1),
        legacySelect: getNextTextFunction,
      );

  @override
  Future<void> restart() => _restartCoordinator(null);

  Future<void> _restartCoordinator(
    Future<TtsSentenceUnit?> Function(TtsPlaybackCoordinator c)? move, {
    Function? legacySelect,
  }) async {
    if (restarting) return;
    restarting = true;
    final epoch = _sessionEpoch + 1;
    try {
      final previousUnit = _currentUnit;
      await stop();
      if (epoch != _sessionEpoch) return;

      final coordinator = _coordinator;
      if (coordinator != null) {
        final bookGen = coordinator.bookGeneration;
        TtsSentenceUnit? target;
        if (move != null) {
          target = await move(coordinator);
          if (epoch != _sessionEpoch || coordinator.bookGeneration != bookGen) {
            return;
          }
          if (target == null) return;
        } else {
          target = previousUnit ?? await coordinator.ensureCurrent();
          if (epoch != _sessionEpoch ||
              coordinator.bookGeneration != bookGen ||
              target == null) {
            return;
          }
        }
        _currentUnit = target;
        _currentVoiceText = target.text;
        updateTtsState(TtsStateEnum.playing);
        unawaited(speak(syncToCurrent: false));
        return;
      }

      if (legacySelect != null) {
        final text = await legacySelect();
        if (epoch != _sessionEpoch) return;
        _currentVoiceText = text?.toString();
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
    if (isLinux) return [];
    try {
      final voices = await flutterTts.getVoices;
      if (voices is List) {
        return voices.map((e) {
          final map = Map<String, dynamic>.from(e);
          return TtsVoice(
            shortName: map['name'] ?? '',
            name: map['name'] ?? '',
            locale: map['locale']?.replaceAll('_', '-') ?? '',
            gender: map['gender']?.toString().toLowerCase() ?? '',
            rawData: map,
          );
        }).toList();
      }
      return [];
    } catch (_) {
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
