import 'package:anx_reader/utils/localization/current_l10n.dart';
import 'dart:async';

import 'package:anx_reader/utils/log/common.dart';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/models/tts_session_state.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:anx_reader/service/tts/tts_text_normalizer.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

class SystemTts extends BaseTts {
  static final SystemTts _instance = SystemTts._internal();

  factory SystemTts() {
    return _instance;
  }

  SystemTts._internal();

  final FlutterTts flutterTts = FlutterTts();

  TtsSentenceDetail? _currentDetail;
  String? _currentVoiceText;
  int _generation = 0;
  int _lastProgressEmitMs = 0;
  bool _handlersConfigured = false;
  Timer? _paramDebounce;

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
  bool get isWeb => kIsWeb;

  @override
  double get volume => Prefs().ttsVolume;

  @override
  set volume(double volume) {
    Prefs().ttsVolume = volume;
    _scheduleInPlaceReplay();
  }

  @override
  double get pitch => Prefs().ttsPitch;

  @override
  set pitch(double pitch) {
    Prefs().ttsPitch = pitch;
    _scheduleInPlaceReplay();
  }

  @override
  double get rate => Prefs().ttsRate;

  @override
  set rate(double rate) {
    Prefs().ttsRate = rate;
    _scheduleInPlaceReplay();
  }

  @override
  bool get isPlaying => ttsStateNotifier.value == TtsStateEnum.playing;

  @override
  String? get currentVoiceText => _currentVoiceText;

  void _scheduleInPlaceReplay() {
    if (!isPlaying) return;
    _paramDebounce?.cancel();
    _paramDebounce = Timer(const Duration(milliseconds: 140), () {
      if (isPlaying) {
        unawaited(restart());
      }
    });
  }

  @override
  Future<void> init(Function getCurrentText, Function getNextText,
      Function getPrevText) async {
    getHereFunction = getCurrentText;
    getNextTextFunction = getNextText;
    getPrevTextFunction = getPrevText;

    await setAwaitOptions();
    _configureProgressHandler();

    if (isAndroid) {
      await getDefaultEngine();
      await getDefaultVoice();
    }
  }

  void _configureProgressHandler() {
    if (_handlersConfigured) return;
    _handlersConfigured = true;
    flutterTts.setProgressHandler(
      (String text, int start, int end, String word) {
        if (!isPlaying) return;
        if (Prefs().isEInkMode || !Prefs().ttsWordHighlight) return;
        if (end <= start) return;
        final now = DateTime.now().millisecondsSinceEpoch;
        if (now - _lastProgressEmitMs < 75) return;
        _lastProgressEmitMs = now;
        epubPlayerKey.currentState?.ttsHighlightWord(start, end);
      },
    );
  }

  Future<void> setAwaitOptions() async {
    await flutterTts.awaitSpeakCompletion(true);
    if (isAndroid) {
      await flutterTts.awaitSynthCompletion(true);
      // Use QUEUE_FLUSH (0) so each sentence is deterministically synchronized
      // with its WebView highlight and page turn.
      await flutterTts.setQueueMode(0);
    }
  }

  Future<void> getDefaultEngine() async {
    await flutterTts.getDefaultEngine;
  }

  Future<void> getDefaultVoice() async {
    await flutterTts.getDefaultVoice;
  }

  Future<void> _applyVoice(String? voiceShortName) async {
    if (voiceShortName == null || voiceShortName.isEmpty) {
      return;
    }

    try {
      final voices = await flutterTts.getVoices;
      if (voices is List) {
        for (final voice in voices) {
          final map = Map<String, dynamic>.from(voice);
          if (map['name'] == voiceShortName) {
            await flutterTts.setVoice({
              'name': map['name'],
              'locale': map['locale'],
            });
            return;
          }
        }
      }
    } catch (error, stackTrace) {
      AnxLog.warning('Unable to apply system TTS voice', error, stackTrace);
    }
  }

  /// For testing a specific voice in settings (matching OnlineTts API)
  Future<void> speakWithVoice(String content, String voiceShortName) async {
    await stop();
    await flutterTts.setVolume(volume);
    await flutterTts.setSpeechRate(rate);
    await flutterTts.setPitch(pitch);
    await _applyVoice(voiceShortName);
    await flutterTts.speak(content);
  }

  Future<void> _runLoop(
    int gen,
    TtsSentenceDetail? initialDetail,
  ) async {
    await setAwaitOptions();
    _configureProgressHandler();

    var detail = initialDetail;
    while (gen == _generation && detail != null && !detail.isEmpty) {
      _currentDetail = detail;
      _currentVoiceText = detail.text;
      _lastProgressEmitMs = 0;

      if (onSentenceActive != null) {
        final shouldContinue = await onSentenceActive!(detail);
        if (!shouldContinue || gen != _generation) {
          return;
        }
      }

      updateTtsState(TtsStateEnum.playing);
      await flutterTts.setVolume(volume);
      await flutterTts.setSpeechRate(rate);
      await flutterTts.setPitch(pitch);
      final selectedVoice = SystemTtsProvider().resolveVoice(null);
      await _applyVoice(selectedVoice);

      if (gen != _generation) return;

      final spokenText = TtsTextNormalizer.fromPrefs().normalize(detail.text);
      if (spokenText.isNotEmpty) {
        try {
          await flutterTts.speak(spokenText);
        } catch (e) {
          if (gen != _generation) return;
          onError?.call(currentL10n.readerTtsSystemError((e).toString()));
        }
      }

      if (gen != _generation || !isPlaying) return;

      final player = epubPlayerKey.currentState;
      if (player == null) {
        updateTtsState(TtsStateEnum.stopped);
        return;
      }
      detail = await player.ttsNextDetail();
    }

    if (gen == _generation) {
      _currentDetail = null;
      _currentVoiceText = null;
      updateTtsState(TtsStateEnum.stopped);
      epubPlayerKey.currentState?.ttsStop();
    }
  }

  @override
  Future<void> speak({String? content}) async {
    final gen = ++_generation;
    await flutterTts.stop();
    if (gen != _generation) return;

    TtsSentenceDetail? detail;
    if (content != null && content.trim().isNotEmpty) {
      detail = TtsSentenceDetail(text: content);
    } else if (_currentDetail != null && !_currentDetail!.isEmpty) {
      final cfi = _currentDetail!.cfi;
      if (cfi != null && cfi.isNotEmpty) {
        detail = await epubPlayerKey.currentState?.ttsHighlightByCfi(cfi) ??
            _currentDetail;
      } else {
        detail = _currentDetail;
      }
    } else {
      detail = await epubPlayerKey.currentState?.ttsStartHereDetail();
      if (detail == null && getHereFunction != null) {
        await getHereFunction!();
        final text = await getNextTextFunction?.call();
        if (text is String && text.trim().isNotEmpty) {
          detail = TtsSentenceDetail(text: text);
        }
      }
    }
    if (gen != _generation) return;
    unawaited(_runLoop(gen, detail));
  }

  @override
  Future<void> speakFromCfi(String cfi) async {
    final gen = ++_generation;
    await flutterTts.stop();
    if (gen != _generation) return;
    final detail = await epubPlayerKey.currentState?.ttsStartFromCfiDetail(cfi);
    if (gen != _generation) return;
    unawaited(_runLoop(gen, detail));
  }

  @override
  Future<void> speakFromCurrentView() async {
    final gen = ++_generation;
    await flutterTts.stop();
    if (gen != _generation) return;
    final detail = await epubPlayerKey.currentState?.ttsStartHereDetail();
    if (gen != _generation) return;
    unawaited(_runLoop(gen, detail));
  }

  @override
  Future<dynamic> stop() async {
    _paramDebounce?.cancel();
    _generation++;
    updateTtsState(TtsStateEnum.stopped);
    final result = await flutterTts.stop();
    _currentDetail = null;
    _currentVoiceText = null;
    return result;
  }

  @override
  Future<void> pause() async {
    _paramDebounce?.cancel();
    _generation++;
    await flutterTts.stop();
    updateTtsState(TtsStateEnum.paused);
  }

  @override
  Future<void> resume() async {
    final gen = ++_generation;
    TtsSentenceDetail? detail = _currentDetail;
    final cfi = detail?.cfi;
    if (cfi != null && cfi.isNotEmpty) {
      detail =
          await epubPlayerKey.currentState?.ttsHighlightByCfi(cfi) ?? detail;
    } else {
      detail ??= await epubPlayerKey.currentState?.ttsCurrentSentenceDetail() ??
          await epubPlayerKey.currentState?.ttsStartHereDetail();
    }
    if (gen != _generation) return;
    unawaited(_runLoop(gen, detail));
  }

  @override
  Future<void> prev() async {
    final gen = ++_generation;
    await flutterTts.stop();
    if (gen != _generation) return;
    final detail = await epubPlayerKey.currentState?.ttsPrevDetail();
    if (gen != _generation) return;
    unawaited(_runLoop(gen, detail));
  }

  @override
  Future<void> next() async {
    final gen = ++_generation;
    await flutterTts.stop();
    if (gen != _generation) return;
    final detail = await epubPlayerKey.currentState?.ttsNextDetail();
    if (gen != _generation) return;
    unawaited(_runLoop(gen, detail));
  }

  @override
  Future<void> nextSection() async {
    final gen = ++_generation;
    await flutterTts.stop();
    if (gen != _generation) return;
    final detail = await epubPlayerKey.currentState?.ttsNextSectionDetail();
    if (gen != _generation) return;
    unawaited(_runLoop(gen, detail));
  }

  @override
  Future<void> prevSection() async {
    final gen = ++_generation;
    await flutterTts.stop();
    if (gen != _generation) return;
    final detail =
        await epubPlayerKey.currentState?.ttsPrevSectionDetail(last: false);
    if (gen != _generation) return;
    unawaited(_runLoop(gen, detail));
  }

  @override
  Future<void> restart() async {
    // Re-speak the current sentence in place with updated rate/pitch/volume
    // without skipping forward.
    final gen = ++_generation;
    await flutterTts.stop();
    if (gen != _generation) return;
    final detail = _currentDetail ??
        await epubPlayerKey.currentState?.ttsCurrentSentenceDetail() ??
        await epubPlayerKey.currentState?.ttsStartHereDetail();
    if (gen != _generation) return;
    unawaited(_runLoop(gen, detail));
  }

  @override
  Future<List<TtsVoice>> getVoices() async {
    try {
      final dynamic voices = await flutterTts.getVoices;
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
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> dispose() async {
    _paramDebounce?.cancel();
    _generation++;
    await flutterTts.stop();
  }
}
