import 'package:anx_reader/utils/localization/current_l10n.dart';
import 'dart:async';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:anx_reader/service/tts/models/tts_segment.dart';
import 'package:anx_reader/service/tts/models/tts_sentence.dart';
import 'package:anx_reader/service/tts/models/tts_session_state.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:anx_reader/service/tts/tts_disk_cache.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:anx_reader/service/tts/tts_service_provider.dart';
import 'package:anx_reader/service/tts/tts_text_normalizer.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

/// Unified streamed/buffered TTS playback engine powering all non-system
/// engines (cloud APIs, OpenAI-compatible servers, custom HTTP, Edge, and
/// on-device Sherpa-ONNX neural models).
///
/// Features:
/// - Text normalization & pronunciation rules before synthesis
/// - Persistent SHA-256 LRU disk cache
/// - Dual-AudioPlayer ping-pong gapless preloading
/// - Live client-side playback rate (zero buffer flush when supported)
/// - Exact word-boundary or duration-estimated karaoke word highlighting
/// - Explicit buffering & error surfacing instead of silent sentence skipping
class OnlineTts extends BaseTts {
  static final OnlineTts _instance = OnlineTts._internal();

  factory OnlineTts() {
    return _instance;
  }

  OnlineTts._internal();

  static const int _bufferCapacity = 10;
  static const int _batchSize = 4;
  static const int _cloudFetchTimeoutSeconds = 18;
  static const int _localFetchTimeoutSeconds = 45;
  static const int _maxRetries = 2;

  final List<AudioPlayer?> _players = [null, null];
  final List<StreamSubscription<void>?> _completeSubs = [null, null];
  int _activePlayerIdx = 0;
  TtsSegment? _preloadedSegment;
  int? _preloadedPlayerIdx;

  final List<TtsSegment> _buffer = [];
  final Set<String> _bufferKeys = {};
  TtsSegment? _currentSegment;
  String? _currentVoiceText;
  int _audioFetchVersion = 0;

  bool _isPrefetcherRunning = false;
  bool _sectionExhausted = false;
  Completer<void>? _prefetcherCompleter;

  bool _isPlayerRunning = false;
  Completer<void>? _playerCompleter;
  Completer<void>? _playbackCompleter;
  Timer? _wordHighlightTimer;

  late Function getHereFunction;
  late Function getNextTextFunction;
  late Function getPrevTextFunction;
  bool isInit = false;
  bool _shouldStop = false;

  TtsServiceProvider? _currentBackend;

  TtsServiceProvider get backend {
    final service = getTtsService(Prefs().ttsService);
    if (_currentBackend?.service != service) {
      _currentBackend = service.provider;
    }
    return _currentBackend!;
  }

  @override
  final ValueNotifier<TtsStateEnum> ttsStateNotifier =
      ValueNotifier<TtsStateEnum>(TtsStateEnum.stopped);

  @override
  void updateTtsState(TtsStateEnum newState) {
    ttsStateNotifier.value = newState;
  }

  @override
  double get volume => Prefs().ttsVolume;

  @override
  set volume(double volume) {
    Prefs().ttsVolume = volume;
    for (final p in _players) {
      p?.setVolume(volume);
    }
  }

  @override
  double get pitch => Prefs().ttsPitch;

  @override
  set pitch(double pitch) {
    Prefs().ttsPitch = pitch;
    _clearPendingAudio();
  }

  @override
  set rate(double rate) {
    Prefs().ttsRate = rate;
    if (backend.supportsClientSideRate) {
      final clamped = rate.clamp(0.5, 2.5);
      for (final p in _players) {
        p?.setPlaybackRate(clamped).catchError((_) {});
      }
    } else {
      _clearPendingAudio();
    }
  }

  @override
  double get rate => Prefs().ttsRate;

  @override
  bool get isPlaying => ttsStateNotifier.value == TtsStateEnum.playing;

  @override
  String? get currentVoiceText => _currentVoiceText;

  @override
  Future<List<TtsVoice>> getVoices() async {
    return await backend.getVoices();
  }

  @override
  Future<void> init(Function getCurrentText, Function getNextText,
      Function getPrevText) async {
    getHereFunction = getCurrentText;
    getNextTextFunction = getNextText;
    getPrevTextFunction = getPrevText;
    isInit = true;
  }

  Future<AudioPlayer> _ensurePlayerAt(int index) async {
    final existing = _players[index];
    if (existing != null) return existing;

    final player = AudioPlayer(playerId: 'anx_tts_slot_$index');
    await player.setReleaseMode(ReleaseMode.stop);
    await player.setPlayerMode(PlayerMode.mediaPlayer);
    await player.setVolume(volume);

    _completeSubs[index] = player.onPlayerComplete.listen((_) {
      if (index == _activePlayerIdx &&
          _playbackCompleter != null &&
          !_playbackCompleter!.isCompleted) {
        _playbackCompleter!.complete();
      }
    });

    _players[index] = player;
    return player;
  }

  Future<void> _disposePlayers() async {
    _stopWordHighlightTimer();
    _preloadedSegment = null;
    _preloadedPlayerIdx = null;
    for (var i = 0; i < _players.length; i++) {
      try {
        await _players[i]?.stop();
      } catch (_) {}
      await _completeSubs[i]?.cancel();
      _completeSubs[i] = null;
      try {
        await _players[i]?.dispose();
      } catch (_) {}
      _players[i] = null;
    }
  }

  String _segmentKey(TtsSentence sentence) {
    if (sentence.cfi != null && sentence.cfi!.isNotEmpty) {
      return sentence.cfi!;
    }
    return '${sentence.text.hashCode}';
  }

  void _resetBuffer() {
    _buffer.clear();
    _bufferKeys.clear();
    _currentSegment = null;
    _currentVoiceText = null;
    _preloadedSegment = null;
    _preloadedPlayerIdx = null;
    _sectionExhausted = false;
  }

  void _clearPendingAudio() {
    _audioFetchVersion++;
    _preloadedSegment = null;
    _preloadedPlayerIdx = null;
    for (final segment in _buffer) {
      segment.chunk = null;
      segment.isSilent = false;
      segment.errorMessage = null;
      segment.fetchVersion = _audioFetchVersion;
    }
  }

  Future<void> _startPrefetcher() async {
    if (_isPrefetcherRunning) return;
    _isPrefetcherRunning = true;
    _prefetcherCompleter = Completer<void>();

    try {
      while (!_shouldStop) {
        final segmentsNeedingAudio = _buffer
            .where((s) => !s.isReady && !s.isSilent && s.errorMessage == null)
            .toList();

        if (segmentsNeedingAudio.isNotEmpty) {
          final effectiveBatch =
              backend.category == TtsProviderCategory.local ? 1 : _batchSize;
          for (var i = 0;
              i < segmentsNeedingAudio.length;
              i += effectiveBatch) {
            if (_shouldStop) break;
            final batch =
                segmentsNeedingAudio.skip(i).take(effectiveBatch).toList();
            await Future.wait(batch.map(_fetchAudioForSegment));
          }
        }

        final neededCount = _bufferCapacity - _buffer.length;
        if (neededCount <= 0 || _sectionExhausted) {
          await Future.delayed(const Duration(milliseconds: 60));
          continue;
        }

        final batchResult = await _collectSentences(neededCount);
        if (batchResult.reachedSectionEnd) {
          _sectionExhausted = true;
        }
        final sentences = batchResult.newSentences;
        if (sentences.isEmpty) {
          await Future.delayed(const Duration(milliseconds: 80));
          continue;
        }

        final newSegments = <TtsSegment>[];
        for (final sentence in sentences) {
          if (_shouldStop) break;
          final key = _segmentKey(sentence);
          if (_bufferKeys.contains(key)) continue;

          _bufferKeys.add(key);
          final segment = TtsSegment(sentence: sentence)
            ..fetchVersion = _audioFetchVersion;
          newSegments.add(segment);
          _buffer.add(segment);
        }

        final effectiveBatch =
            backend.category == TtsProviderCategory.local ? 1 : _batchSize;
        for (var i = 0; i < newSegments.length; i += effectiveBatch) {
          if (_shouldStop) break;
          final batch = newSegments.skip(i).take(effectiveBatch).toList();
          await Future.wait(batch.map(_fetchAudioForSegment));
        }
      }
    } catch (e) {
      AnxLog.severe('Prefetcher error: $e');
    } finally {
      _isPrefetcherRunning = false;
      if (_prefetcherCompleter != null && !_prefetcherCompleter!.isCompleted) {
        _prefetcherCompleter!.complete();
      }
      _prefetcherCompleter = null;
    }
  }

  /// Computes deterministic JS peek parameters for rolling prefetch without
  /// re-peeking already-buffered sentences or prematurely flagging end-of-chapter.
  static ({bool includeCurrent, int offset}) computePrefetchParams({
    required int bufferLength,
    required bool hasCurrentSegment,
  }) {
    final includeCurrent = bufferLength == 0 && !hasCurrentSegment;
    final offset = includeCurrent ? 1 : bufferLength + 1;
    return (includeCurrent: includeCurrent, offset: offset);
  }

  Future<({List<TtsSentence> newSentences, bool reachedSectionEnd})>
      _collectSentences(int count) async {
    final state = epubPlayerKey.currentState;
    if (state == null) {
      return (newSentences: const <TtsSentence>[], reachedSectionEnd: false);
    }

    try {
      final params = computePrefetchParams(
        bufferLength: _buffer.length,
        hasCurrentSegment: _currentSegment != null,
      );
      final sentences = await state.ttsCollectDetails(
        count: count,
        includeCurrent: params.includeCurrent,
        offset: params.offset,
      );

      final newSentences = <TtsSentence>[];
      for (final s in sentences) {
        final key = _segmentKey(s);
        if (!_bufferKeys.contains(key)) {
          newSentences.add(s);
        }
      }
      final reachedEnd = sentences.length < count;
      return (newSentences: newSentences, reachedSectionEnd: reachedEnd);
    } catch (e) {
      AnxLog.severe('Collect sentences error: $e');
      return (newSentences: const <TtsSentence>[], reachedSectionEnd: false);
    }
  }

  Future<void> _fetchAudioForSegment(TtsSegment segment) async {
    if (_shouldStop || segment.isReady) return;

    final targetVersion = segment.fetchVersion;
    final normalizedText =
        TtsTextNormalizer.fromPrefs().normalize(segment.sentence.text);
    if (normalizedText.isEmpty) {
      if (segment.fetchVersion == targetVersion) {
        segment.isSilent = true;
      }
      return;
    }

    final currentBackend = backend;
    final synthRate = currentBackend.supportsClientSideRate ? 1.0 : rate;
    String voiceId = '';
    try {
      voiceId = currentBackend.getSelectedVoice();
    } catch (error, stackTrace) {
      AnxLog.warning('Unable to resolve TTS cache voice', error, stackTrace);
    }

    final cacheKey = TtsDiskCache.buildKey(
      engineId: currentBackend.serviceId,
      voiceId: voiceId,
      rate: synthRate,
      pitch: pitch,
      text: normalizedText,
    );

    final cached = await TtsDiskCache.instance.get(cacheKey);
    if (cached != null && cached.isNotEmpty) {
      if (segment.fetchVersion == targetVersion) {
        segment.chunk = cached;
      }
      return;
    }

    final timeoutSecs = currentBackend.category == TtsProviderCategory.local
        ? _localFetchTimeoutSeconds
        : _cloudFetchTimeoutSeconds;

    String? lastError;
    for (var attempt = 0; attempt <= _maxRetries; attempt++) {
      if (_shouldStop || segment.isReady) return;

      try {
        final chunk = await currentBackend
            .synthesize(
              normalizedText,
              null,
              synthRate,
              pitch,
            )
            .timeout(Duration(seconds: timeoutSecs));

        if (segment.fetchVersion != targetVersion) return;

        if (chunk.isEmpty) {
          segment.isSilent = true;
        } else {
          segment.chunk = chunk;
          unawaited(TtsDiskCache.instance.put(cacheKey, chunk));
        }
        return;
      } on TimeoutException {
        lastError = currentL10n.readerTtsTimeout;
      } catch (e) {
        AnxLog.severe('TTS synth error (attempt ${attempt + 1}): $e');
        lastError = _friendlyErrorMessage(e);
        // Do not burn retries on obvious configuration/auth errors.
        if (_isFatalConfigError(e)) break;
      }
    }

    if (segment.fetchVersion == targetVersion) {
      segment.errorMessage = lastError ?? currentL10n.readerTtsSynthesisFailed;
    }
  }

  bool _isFatalConfigError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('missing') ||
        msg.contains('401') ||
        msg.contains('403') ||
        msg.contains('no voice selected') ||
        msg.contains('model not installed') ||
        msg.contains('unauthorized');
  }

  String _friendlyErrorMessage(Object error) {
    final raw = error.toString().replaceFirst('Exception: ', '').trim();
    if (raw.length > 140) return '${raw.substring(0, 140)}…';
    return raw;
  }

  Future<void> _preloadNextIfAvailable() async {
    if (_shouldStop || _buffer.isEmpty) return;
    final nextSeg = _buffer.first;
    if (nextSeg.isSilent || nextSeg.chunk == null || nextSeg.chunk!.isEmpty) {
      return;
    }
    if (_preloadedSegment == nextSeg) return;

    final standbyIdx = 1 - _activePlayerIdx;
    try {
      final standby = await _ensurePlayerAt(standbyIdx);
      await standby.stop();
      await standby.setSource(
        BytesSource(nextSeg.chunk!.bytes, mimeType: nextSeg.chunk!.mimeType),
      );
      await standby.setVolume(volume);
      if (backend.supportsClientSideRate) {
        await standby.setPlaybackRate(rate.clamp(0.5, 2.5)).catchError((_) {});
      }
      _preloadedSegment = nextSeg;
      _preloadedPlayerIdx = standbyIdx;
    } catch (_) {
      _preloadedSegment = null;
      _preloadedPlayerIdx = null;
    }
  }

  void _stopWordHighlightTimer() {
    _wordHighlightTimer?.cancel();
    _wordHighlightTimer = null;
  }

  void _startWordHighlightTracker({
    required AudioPlayer player,
    required String text,
    required TtsAudioChunk chunk,
    required double playbackRate,
  }) {
    _stopWordHighlightTimer();
    if (Prefs().isEInkMode || !Prefs().ttsWordHighlight) return;
    if (text.trim().isEmpty) return;

    final boundaries = chunk.wordBoundaries;
    final estimatedSpans =
        boundaries.isEmpty ? _buildEstimatedSpans(text) : const <(int, int)>[];

    final stopwatch = Stopwatch()..start();
    var lastStart = -1;
    var lastEnd = -1;
    Duration? resolvedDuration = chunk.duration;

    if (resolvedDuration == null) {
      player.getDuration().then((d) {
        if (d != null && d.inMilliseconds > 0) {
          resolvedDuration = d;
        }
      }).catchError((_) {});
    }

    _wordHighlightTimer =
        Timer.periodic(const Duration(milliseconds: 70), (timer) async {
      if (_shouldStop || !isPlaying) {
        timer.cancel();
        return;
      }

      int elapsedMs = (stopwatch.elapsedMilliseconds * playbackRate).round();
      try {
        final pos = await player.getCurrentPosition();
        if (pos != null && pos.inMilliseconds > 0) {
          elapsedMs = pos.inMilliseconds;
        }
      } catch (_) {}

      int? targetStart;
      int? targetEnd;

      if (boundaries.isNotEmpty) {
        for (final b in boundaries) {
          if (elapsedMs >= b.offsetMs &&
              elapsedMs <= b.offsetMs + b.durationMs + 120) {
            targetStart = b.charStart;
            targetEnd = b.charEnd;
            break;
          }
        }
      } else if (estimatedSpans.isNotEmpty) {
        final totalMs = resolvedDuration?.inMilliseconds ??
            _estimateDurationMs(text, playbackRate);
        if (totalMs > 0) {
          final progress = (elapsedMs / totalMs).clamp(0.0, 0.999);
          final idx = (progress * estimatedSpans.length)
              .floor()
              .clamp(0, estimatedSpans.length - 1);
          targetStart = estimatedSpans[idx].$1;
          targetEnd = estimatedSpans[idx].$2;
        }
      }

      if (targetStart != null &&
          targetEnd != null &&
          targetEnd > targetStart &&
          (targetStart != lastStart || targetEnd != lastEnd)) {
        lastStart = targetStart;
        lastEnd = targetEnd;
        epubPlayerKey.currentState?.ttsHighlightWord(targetStart, targetEnd);
      }
    });
  }

  static int _estimateDurationMs(String text, double playbackRate) {
    // Rough average: ~210ms per CJK char, ~75ms per Latin char at 1.0x
    var ms = 0.0;
    for (final code in text.runes) {
      if (code >= 0x4E00 && code <= 0x9FFF) {
        ms += 210;
      } else if (code == 32) {
        ms += 30;
      } else {
        ms += 75;
      }
    }
    return (ms / playbackRate.clamp(0.5, 2.5)).round().clamp(400, 30000);
  }

  static List<(int, int)> _buildEstimatedSpans(String text) {
    final spans = <(int, int)>[];
    final tokenRegex =
        RegExp(r'[A-Za-z0-9]+|[\u4E00-\u9FFF]{1,3}|[\u3040-\u30FF]{1,3}');
    for (final match in tokenRegex.allMatches(text)) {
      if (match.end > match.start) {
        spans.add((match.start, match.end));
      }
    }
    return spans;
  }

  Future<void> _startPlayer() async {
    if (_isPlayerRunning) return;
    _isPlayerRunning = true;
    _playerCompleter = Completer<void>();

    await _ensurePlayerAt(0);

    try {
      while (!_shouldStop) {
        while (_buffer.isEmpty && !_shouldStop) {
          if (_sectionExhausted) {
            final nextChapterFirst =
                await epubPlayerKey.currentState?.ttsNextSectionDetail();
            if (nextChapterFirst == null || _shouldStop) {
              _shouldStop = true;
              break;
            }
            if (onChapterBoundaryReached != null) {
              final shouldContinue =
                  await onChapterBoundaryReached!(nextChapterFirst);
              if (!shouldContinue || _shouldStop) {
                _shouldStop = true;
                break;
              }
            }
            _bufferKeys.clear();
            _currentSegment = null;
            _sectionExhausted = false;
            continue;
          }
          onBufferingChanged?.call(true);
          await Future.delayed(const Duration(milliseconds: 50));
        }
        if (_shouldStop) break;

        final segment = _buffer.first;
        var notifiedBuffering = false;
        while (
            !segment.isReady && segment.errorMessage == null && !_shouldStop) {
          if (!notifiedBuffering) {
            notifiedBuffering = true;
            onBufferingChanged?.call(true);
          }
          await Future.delayed(const Duration(milliseconds: 30));
        }
        onBufferingChanged?.call(false);
        if (_shouldStop) break;

        if (segment.errorMessage != null) {
          final err = segment.errorMessage!;
          // Pause cleanly and surface the error instead of silently skipping.
          updateTtsState(TtsStateEnum.paused);
          onError?.call(err);
          _shouldStop = true;
          break;
        }

        _buffer.removeAt(0);
        _currentSegment = segment;
        _currentVoiceText = segment.sentence.text;

        final detail = await _highlightSegment(segment);
        if (detail != null && onSentenceActive != null) {
          final shouldContinue = await onSentenceActive!(detail);
          if (!shouldContinue || _shouldStop) {
            _shouldStop = true;
            break;
          }
        }

        if (segment.isSilent ||
            segment.chunk == null ||
            segment.chunk!.isEmpty) {
          await Future.delayed(const Duration(milliseconds: 60));
          _currentSegment = null;
          continue;
        }

        final chunk = segment.chunk!;
        final effectiveRate =
            backend.supportsClientSideRate ? rate.clamp(0.5, 2.5) : 1.0;

        AudioPlayer activePlayer;
        final usedPreloaded =
            _preloadedSegment == segment && _preloadedPlayerIdx != null;
        if (usedPreloaded) {
          _activePlayerIdx = _preloadedPlayerIdx!;
          activePlayer = await _ensurePlayerAt(_activePlayerIdx);
          _preloadedSegment = null;
          _preloadedPlayerIdx = null;
        } else {
          activePlayer = await _ensurePlayerAt(_activePlayerIdx);
        }

        _playbackCompleter = Completer<void>();

        try {
          if (usedPreloaded) {
            await activePlayer
                .setPlaybackRate(effectiveRate)
                .catchError((_) {});
            await activePlayer.resume();
          } else {
            await activePlayer.play(
              BytesSource(chunk.bytes, mimeType: chunk.mimeType),
            );
            if ((effectiveRate - 1.0).abs() > 0.01) {
              await activePlayer
                  .setPlaybackRate(effectiveRate)
                  .catchError((_) {});
            }
          }

          // Kick off gapless preload for the upcoming segment while this plays
          unawaited(_preloadNextIfAvailable());

          _startWordHighlightTracker(
            player: activePlayer,
            text: segment.sentence.text,
            chunk: chunk,
            playbackRate: effectiveRate,
          );

          await _playbackCompleter!.future;
        } catch (e) {
          AnxLog.severe('Playback error: $e');
          onError?.call(currentL10n
              .readerTtsPlaybackFailed((_friendlyErrorMessage(e)).toString()));
        } finally {
          _stopWordHighlightTimer();
        }

        _playbackCompleter = null;
        _currentSegment = null;
      }
    } catch (e) {
      AnxLog.severe('Player loop error: $e');
    } finally {
      _stopWordHighlightTimer();
      onBufferingChanged?.call(false);
      _isPlayerRunning = false;
      if (_playerCompleter != null && !_playerCompleter!.isCompleted) {
        _playerCompleter!.complete();
      }
      _playerCompleter = null;
      if (ttsStateNotifier.value == TtsStateEnum.playing && _shouldStop) {
        updateTtsState(TtsStateEnum.stopped);
        epubPlayerKey.currentState?.ttsStop();
      }
    }
  }

  Future<TtsSentenceDetail?> _highlightSegment(TtsSegment segment) async {
    final state = epubPlayerKey.currentState;
    final cfi = segment.sentence.cfi;
    if (state == null || cfi == null || cfi.isEmpty) {
      return TtsSentenceDetail(text: segment.sentence.text, cfi: cfi);
    }
    try {
      return await state.ttsHighlightByCfi(cfi) ??
          TtsSentenceDetail(text: segment.sentence.text, cfi: cfi);
    } catch (_) {
      return TtsSentenceDetail(text: segment.sentence.text, cfi: cfi);
    }
  }

  Future<void> _startLoops() async {
    _shouldStop = false;
    _sectionExhausted = false;
    updateTtsState(TtsStateEnum.playing);
    unawaited(_startPrefetcher());
    await _startPlayer();
  }

  @override
  Future<void> speak({String? content}) async {
    if (content != null && content.trim().isNotEmpty) {
      await speakWithVoice(content, null);
      return;
    }
    await epubPlayerKey.currentState?.ttsStartHereDetail();
    await _startLoops();
  }

  @override
  Future<void> speakFromCfi(String cfi) async {
    await stop();
    await epubPlayerKey.currentState?.ttsStartFromCfiDetail(cfi);
    await _startLoops();
  }

  @override
  Future<void> speakFromCurrentView() async {
    await stop();
    await epubPlayerKey.currentState?.ttsStartHereDetail();
    await _startLoops();
  }

  @override
  Future<void> stop() async {
    _shouldStop = true;
    _stopWordHighlightTimer();
    onBufferingChanged?.call(false);
    updateTtsState(TtsStateEnum.stopped);

    if (_playbackCompleter != null && !_playbackCompleter!.isCompleted) {
      _playbackCompleter!.complete();
    }

    await _prefetcherCompleter?.future;
    await _playerCompleter?.future;

    await _disposePlayers();
    _resetBuffer();
  }

  @override
  Future<void> pause() async {
    _stopWordHighlightTimer();
    await _players[_activePlayerIdx]?.pause();
    updateTtsState(TtsStateEnum.paused);
  }

  @override
  Future<void> resume() async {
    final active = _players[_activePlayerIdx];
    if (active == null || !_isPlayerRunning) {
      // Recover cleanly after an error pause or cold resume.
      await restart();
      return;
    }
    await active.resume();
    updateTtsState(TtsStateEnum.playing);
  }

  @override
  Future<void> prev() async {
    await stop();
    await epubPlayerKey.currentState?.ttsPrevDetail();
    await _startLoops();
  }

  @override
  Future<void> next() async {
    await stop();
    await epubPlayerKey.currentState?.ttsNextDetail();
    await _startLoops();
  }

  @override
  Future<void> nextSection() async {
    await stop();
    await epubPlayerKey.currentState?.ttsNextSectionDetail();
    await _startLoops();
  }

  @override
  Future<void> prevSection() async {
    await stop();
    await epubPlayerKey.currentState?.ttsPrevSectionDetail(last: false);
    await _startLoops();
  }

  @override
  Future<void> restart() async {
    await stop();
    await epubPlayerKey.currentState?.ttsCurrentSentenceDetail();
    await _startLoops();
  }

  /// Auditions a specific voice (or currently configured voice when [voice] is
  /// null) with optional [serviceOverride] without disrupting book position.
  Future<void> speakWithVoice(
    String content,
    String? voice, {
    String? serviceOverride,
  }) async {
    await stop();
    final audioPlayer = await _ensurePlayerAt(0);
    _activePlayerIdx = 0;

    final provider = serviceOverride != null
        ? getTtsService(serviceOverride).provider
        : backend;
    final synthRate = provider.supportsClientSideRate ? 1.0 : rate;
    final chunk = await provider.synthesize(content, voice, synthRate, pitch);
    if (chunk.isNotEmpty) {
      await audioPlayer
          .play(BytesSource(chunk.bytes, mimeType: chunk.mimeType));
      if (provider.supportsClientSideRate && (rate - 1.0).abs() > 0.01) {
        await audioPlayer
            .setPlaybackRate(rate.clamp(0.5, 2.5))
            .catchError((_) {});
      }
    }
  }

  @override
  Future<void> dispose() async {
    await stop();
    isInit = false;
  }
}
