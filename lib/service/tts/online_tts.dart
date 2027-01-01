import 'dart:async';
import 'dart:typed_data';

import 'package:anx_platform_plugins/anx_platform_plugins.dart' as plugins;
import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/reader_bridge/typed_reader_bridge.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/models/tts_segment.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:anx_reader/service/tts/tts_playback_coordinator.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:anx_reader/service/tts/tts_service_provider.dart';
import 'package:anx_reader/service/tts/tts_text_source.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

typedef OnlineTtsSynthesizer = Future<Uint8List> Function(
  String text,
  String? voice,
  double rate,
  double pitch,
);

/// Thin audio sink wrapper so [OnlineTts] can be tested without platform audio.
abstract interface class TtsAudioOutput {
  Stream<void> get onComplete;
  Future<void> setVolume(double volume);
  Future<void> playBytes(Uint8List bytes);
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();
}

final class _AudioPlayersOutput implements TtsAudioOutput {
  _AudioPlayersOutput(this._player);

  final AudioPlayer _player;

  static Future<_AudioPlayersOutput> create(double volume) async {
    final player = AudioPlayer();
    await player.setReleaseMode(ReleaseMode.stop);
    await player.setPlayerMode(PlayerMode.mediaPlayer);
    await player.setVolume(volume);
    return _AudioPlayersOutput(player);
  }

  @override
  Stream<void> get onComplete => _player.onPlayerComplete;

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> playBytes(Uint8List bytes) =>
      _player.play(plugins.bytesAudioSource(bytes));

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}

class OnlineTts extends BaseTts {
  static final OnlineTts _instance = OnlineTts._internal();

  factory OnlineTts() {
    return _instance;
  }

  OnlineTts._internal()
      : _audioOutputFactory = _AudioPlayersOutput.create,
        _synthesizerOverride = null,
        _bufferPollInterval = const Duration(milliseconds: 50),
        _readyPollInterval = const Duration(milliseconds: 30),
        _silentDelay = const Duration(milliseconds: 100);

  @visibleForTesting
  OnlineTts.forTesting({
    required Future<TtsAudioOutput> Function(double volume) audioOutputFactory,
    required OnlineTtsSynthesizer synthesizer,
    Duration bufferPollInterval = const Duration(milliseconds: 5),
    Duration readyPollInterval = const Duration(milliseconds: 5),
    Duration silentDelay = Duration.zero,
  })  : _audioOutputFactory = audioOutputFactory,
        _synthesizerOverride = synthesizer,
        _bufferPollInterval = bufferPollInterval,
        _readyPollInterval = readyPollInterval,
        _silentDelay = silentDelay;

  // ============ Configuration ============
  static const int _bufferCapacity = 10;
  static const int _batchSize = 5; // Max concurrent fetches
  static const int _fetchTimeoutSeconds = 10;
  static const int _maxRetries = 2;

  final Future<TtsAudioOutput> Function(double volume) _audioOutputFactory;
  final OnlineTtsSynthesizer? _synthesizerOverride;
  final Duration _bufferPollInterval;
  final Duration _readyPollInterval;
  final Duration _silentDelay;

  // ============ Audio Player ============
  TtsAudioOutput? _player;
  StreamSubscription<void>? _playerCompleteSubscription;

  // ============ Ordered Buffer ============
  // Segments are added in order; audio is fetched in background.
  final List<TtsSegment> _buffer = [];
  final Set<String> _bufferKeys = {};
  final Expando<int> _inFlightVersions = Expando<int>('onlineTtsInFlightVersion');
  TtsSegment? _currentSegment;
  String? _currentVoiceText;
  int _audioFetchVersion = 0; // Version counter for audio fetches
  Completer<void> _fetchVersionChanged = Completer<void>();

  // ============ Separated Prefetcher State ============
  TtsCursor? _prefetchCursor;
  bool _prefetchNeedsCurrent = true;
  bool _prefetchExhausted = false;
  int _prefetchBookGeneration = -1;
  int _prefetchSessionGeneration = -1;
  int _prefetchSourceGeneration = -1;
  int _prefetchEpoch = 0;
  Completer<void> _prefetchWake = Completer<void>();
  bool _isPrefetcherRunning = false;
  Completer<void>? _prefetcherCompleter;

  // ============ Player State ============
  bool _isPlayerRunning = false;
  Completer<void>? _playerCompleter;
  Completer<void>? _playbackCompleter;

  // ============ Lifecycle ============
  TtsPlaybackCoordinator? _coordinator;
  int _speakEpoch = 0;
  Function? getHereFunction;
  Function? getNextTextFunction;
  Function? getPrevTextFunction;
  bool isInit = false;
  bool _shouldStop = false;
  int _readerCollectionFailures = 0;

  // ============ Backend ============
  TtsServiceProvider? _currentBackend;

  TtsServiceProvider get backend {
    final service = getTtsService(Prefs().ttsService);
    if (_currentBackend?.service != service) {
      _currentBackend = service.provider;
    }
    return _currentBackend!;
  }

  // ============ TtsStateNotifier ============
  @override
  final ValueNotifier<TtsStateEnum> ttsStateNotifier =
      ValueNotifier<TtsStateEnum>(TtsStateEnum.stopped);

  @override
  void updateTtsState(TtsStateEnum newState) {
    ttsStateNotifier.value = newState;
  }

  // ============ Properties ============
  @override
  double get volume => Prefs().ttsVolume;

  @override
  set volume(double volume) {
    Prefs().ttsVolume = volume;
    _player?.setVolume(volume);
  }

  @override
  double get pitch => Prefs().ttsPitch;

  @override
  set pitch(double pitch) {
    Prefs().ttsPitch = pitch;
    // Clear pending audio so it will be re-fetched with new pitch.
    _clearPendingAudio();
  }

  @override
  set rate(double rate) {
    Prefs().ttsRate = rate;
    // Clear pending audio so it will be re-fetched with new rate.
    _clearPendingAudio();
  }

  @override
  double get rate => Prefs().ttsRate;

  @visibleForTesting
  int get audioFetchVersion => _audioFetchVersion;

  @override
  bool get isPlaying => ttsStateNotifier.value == TtsStateEnum.playing;

  @override
  String? get currentVoiceText => _currentVoiceText;

  @override
  Future<List<TtsVoice>> getVoices() async {
    return await backend.getVoices();
  }

  // ============ Initialization ============
  @override
  Future<void> init(Function getCurrentText, Function getNextText,
      Function getPrevText) async {
    _speakEpoch++;
    _prefetchEpoch++;
    _audioFetchVersion++;
    _signalFetchVersionChanged();
    _signalPrefetchWake();
    if (_isPlayerRunning || _isPrefetcherRunning) {
      await stop();
    } else {
      _resetBuffer();
    }
    _coordinator = null;
    getHereFunction = getCurrentText;
    getNextTextFunction = getNextText;
    getPrevTextFunction = getPrevText;
    isInit = true;
  }

  @override
  Future<void> initCoordinator(TtsPlaybackCoordinator coordinator) async {
    _speakEpoch++;
    _prefetchEpoch++;
    _audioFetchVersion++;
    _signalFetchVersionChanged();
    _signalPrefetchWake();
    if (_isPlayerRunning || _isPrefetcherRunning) {
      await stop();
    } else {
      _resetBuffer();
    }
    _coordinator = coordinator;
    getHereFunction = null;
    getNextTextFunction = null;
    getPrevTextFunction = null;
    isInit = true;
  }

  // ============ Audio Player Management ============
  Future<TtsAudioOutput> _ensurePlayer() async {
    if (_player != null) return _player!;

    final player = await _audioOutputFactory(volume);
    _player = player;
    _playerCompleteSubscription = player.onComplete.listen((_) {
      final playing = _playbackCompleter;
      if (playing != null && !playing.isCompleted) playing.complete();
    });
    return player;
  }

  Future<void> _disposePlayer() async {
    await _player?.stop();
    await _playerCompleteSubscription?.cancel();
    _playerCompleteSubscription = null;
    await _player?.dispose();
    _player = null;
  }

  // ============ Buffer Management ============
  String _segmentKey(TtsSentenceUnit unit) {
    if (unit.cfi != null && unit.cfi!.isNotEmpty) {
      return '${unit.spineIndex}:${unit.sentenceIndex}:${unit.cfi}';
    }
    return '${unit.spineIndex}:${unit.sentenceIndex}:${unit.charOffset}:${unit.text.hashCode}';
  }

  void _signalFetchVersionChanged() {
    final signal = _fetchVersionChanged;
    _fetchVersionChanged = Completer<void>();
    if (!signal.isCompleted) signal.complete();
  }

  void _signalPrefetchWake() {
    final signal = _prefetchWake;
    _prefetchWake = Completer<void>();
    if (!signal.isCompleted) signal.complete();
  }

  void _resetBuffer() {
    _buffer.clear();
    _bufferKeys.clear();
    _currentSegment = null;
    _currentVoiceText = null;
    _prefetchCursor = null;
    _prefetchNeedsCurrent = true;
    _prefetchExhausted = false;
    _prefetchBookGeneration = -1;
    _prefetchSessionGeneration = -1;
    _prefetchSourceGeneration = -1;
  }

  /// Clears audio for all pending segments (not currently playing) so they
  /// will be re-fetched with new settings and invalidates in-flight fetches.
  void _clearPendingAudio() {
    _audioFetchVersion++;
    for (final segment in _buffer) {
      segment.audio = null;
      segment.isSilent = false;
      segment.fetchVersion = _audioFetchVersion;
    }
    _signalFetchVersionChanged();
    _signalPrefetchWake();
    AnxLog.info(
      'Cleared pending audio buffer - will re-fetch with new settings (version: $_audioFetchVersion)',
    );
  }

  bool _isSessionActive(
    int epoch,
    TtsPlaybackCoordinator coordinator,
    int bookGen,
    int sessionGen,
  ) {
    return !_shouldStop &&
        _speakEpoch == epoch &&
        identical(_coordinator, coordinator) &&
        coordinator.bookGeneration == bookGen &&
        coordinator.sessionGeneration == sessionGen;
  }

  void _syncPrefetchCursor(
    TtsPlaybackCoordinator coordinator, {
    required int bookGen,
    required int sessionGen,
  }) {
    if (_prefetchCursor == null ||
        _prefetchBookGeneration != bookGen ||
        _prefetchSessionGeneration != sessionGen ||
        _prefetchSourceGeneration != coordinator.sourceGeneration) {
      _prefetchCursor = coordinator.createPrefetchCursor();
      _prefetchNeedsCurrent = _buffer.isEmpty && _currentSegment == null;
      _prefetchExhausted = false;
      _prefetchBookGeneration = bookGen;
      _prefetchSessionGeneration = sessionGen;
      _prefetchSourceGeneration = coordinator.sourceGeneration;
      _prefetchEpoch++;
    }
  }

  // ============ Producer: Prefetcher Loop ============
  Future<void> _startPrefetcher({
    required int epoch,
    required TtsPlaybackCoordinator coordinator,
    required int bookGen,
    required int sessionGen,
  }) async {
    if (_isPrefetcherRunning) return;
    _isPrefetcherRunning = true;
    _prefetcherCompleter = Completer<void>();

    try {
      while (_isSessionActive(epoch, coordinator, bookGen, sessionGen)) {
        _syncPrefetchCursor(
          coordinator,
          bookGen: bookGen,
          sessionGen: sessionGen,
        );

        // Re-fetch segments cleared by rate/pitch changes or freshly seeded
        // after a cross-page advance without stalling on superseded fetches.
        final segmentsNeedingAudio = _buffer
            .where((s) =>
                !s.isReady &&
                !s.isSilent &&
                _inFlightVersions[s] != s.fetchVersion)
            .toList();
        if (segmentsNeedingAudio.isNotEmpty) {
          final versionSignal = _fetchVersionChanged.future;
          for (var i = 0; i < segmentsNeedingAudio.length; i += _batchSize) {
            if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen)) {
              break;
            }
            final batch =
                segmentsNeedingAudio.skip(i).take(_batchSize).toList();
            final futures = batch
                .map(
                  (segment) => _fetchAudioForSegment(
                    segment,
                    epoch: epoch,
                    coordinator: coordinator,
                    bookGen: bookGen,
                    sessionGen: sessionGen,
                  ),
                )
                .toList();
            for (final f in futures) {
              unawaited(f);
            }
            await Future.any([Future.wait(futures), versionSignal]);
          }
          continue;
        }

        final neededCount = _bufferCapacity - _buffer.length;
        if (neededCount <= 0 || _prefetchExhausted) {
          await Future.any([
            Future.delayed(_bufferPollInterval),
            _prefetchWake.future,
          ]);
          continue;
        }

        final prefetchEpoch = _prefetchEpoch;
        final units = await _collectUnits(
          coordinator,
          neededCount,
          epoch: epoch,
          bookGen: bookGen,
          sessionGen: sessionGen,
        );
        if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen)) break;
        if (prefetchEpoch != _prefetchEpoch) {
          // Player re-anchored prefetching (e.g. after crossing a PDF/WebView
          // page boundary) while this peek was in flight; discard stale result.
          continue;
        }

        if (units == null) {
          // Transient or fatal collection error; avoid marking exhausted.
          await Future.any([
            Future.delayed(_bufferPollInterval * 2),
            _prefetchWake.future,
          ]);
          continue;
        }
        if (units.isEmpty) {
          _prefetchExhausted = true;
          await Future.any([
            Future.delayed(_bufferPollInterval * 2),
            _prefetchWake.future,
          ]);
          continue;
        }

        // Enqueue placeholder segments in strict order with current version.
        final newSegments = <TtsSegment>[];
        for (final unit in units) {
          if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen)) {
            break;
          }
          final key = _segmentKey(unit);
          if (_bufferKeys.contains(key)) continue;

          _bufferKeys.add(key);
          final segment = TtsSegment(
            unit: unit,
            fetchVersion: _audioFetchVersion,
          );
          newSegments.add(segment);
          _buffer.add(segment);
        }

        final versionSignal = _fetchVersionChanged.future;
        for (var i = 0; i < newSegments.length; i += _batchSize) {
          if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen)) {
            break;
          }
          final batch = newSegments.skip(i).take(_batchSize).toList();
          final futures = batch
              .map(
                (segment) => _fetchAudioForSegment(
                  segment,
                  epoch: epoch,
                  coordinator: coordinator,
                  bookGen: bookGen,
                  sessionGen: sessionGen,
                ),
              )
              .toList();
          for (final f in futures) {
            unawaited(f);
          }
          await Future.any([Future.wait(futures), versionSignal]);
        }
      }
    } catch (e) {
      AnxLog.severe('Prefetcher error: ${e.runtimeType}');
    } finally {
      _isPrefetcherRunning = false;
      _prefetcherCompleter?.complete();
      _prefetcherCompleter = null;
    }
  }

  Future<void> _abortReaderPlayback() async {
    _shouldStop = true;
    _signalFetchVersionChanged();
    _signalPrefetchWake();
    updateTtsState(TtsStateEnum.stopped);
    final playing = _playbackCompleter;
    if (playing != null && !playing.isCompleted) playing.complete();
    try {
      await _player?.stop();
    } catch (_) {}
  }

  Future<List<TtsSentenceUnit>?> _collectUnits(
    TtsPlaybackCoordinator coordinator,
    int count, {
    required int epoch,
    required int bookGen,
    required int sessionGen,
  }) async {
    final prefetchCursor = _prefetchCursor;
    if (prefetchCursor == null) return const [];

    try {
      final includeCurrent = _prefetchNeedsCurrent;
      final units = await coordinator.peekNextFrom(
        prefetchCursor,
        count,
        includeCurrent: includeCurrent,
        expectedBookGeneration: bookGen,
        expectedSessionGeneration: sessionGen,
      );
      if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen)) {
        return const [];
      }
      _readerCollectionFailures = 0;
      _prefetchSourceGeneration = coordinator.sourceGeneration;
      if (units.isNotEmpty) {
        _prefetchNeedsCurrent = false;
      }
      return units;
    } catch (e) {
      if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen)) {
        return const [];
      }
      AnxLog.severe('Collect sentences error: ${e.runtimeType}');
      if (e is ReaderBridgeDisposedException ||
          ++_readerCollectionFailures >= 3) {
        await _abortReaderPlayback();
      }
      return null;
    }
  }

  Future<Uint8List> _synthesize(String text, {String? voice}) {
    final override = _synthesizerOverride;
    if (override != null) {
      return override(text, voice, rate, pitch);
    }
    return backend.speak(text, voice, rate, pitch);
  }

  Future<void> _fetchAudioForSegment(
    TtsSegment segment, {
    required int epoch,
    required TtsPlaybackCoordinator coordinator,
    required int bookGen,
    required int sessionGen,
  }) async {
    if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen) ||
        segment.isReady) {
      return;
    }

    final targetVersion = segment.fetchVersion;
    if (_inFlightVersions[segment] == targetVersion) return;
    _inFlightVersions[segment] = targetVersion;

    try {
      for (var attempt = 0; attempt <= _maxRetries; attempt++) {
        if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen) ||
            segment.isReady) {
          return;
        }
        if (segment.fetchVersion != targetVersion) return;

        try {
          final bytes = await _synthesize(segment.unit.text)
              .timeout(Duration(seconds: _fetchTimeoutSeconds));

          if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen) ||
              segment.fetchVersion != targetVersion) {
            AnxLog.info(
              'Audio fetch completed but session/version changed - discarding '
              '(segment version: ${segment.fetchVersion}, target: $targetVersion)',
            );
            return;
          }

          if (bytes.isEmpty) {
            segment.isSilent = true;
          } else {
            segment.audio = bytes;
          }
          return;
        } on TimeoutException {
          if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen) ||
              segment.fetchVersion != targetVersion) {
            return;
          }
          AnxLog.severe(
            'Fetch timeout (attempt ${attempt + 1}/${_maxRetries + 1})',
          );
          if (attempt == _maxRetries && segment.fetchVersion == targetVersion) {
            segment.isSilent = true;
          }
        } catch (e) {
          if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen) ||
              segment.fetchVersion != targetVersion) {
            return;
          }
          AnxLog.severe(
            'Fetch error (attempt ${attempt + 1}): ${e.runtimeType}',
          );
          if (attempt == _maxRetries && segment.fetchVersion == targetVersion) {
            segment.isSilent = true;
          }
        }
      }
    } finally {
      if (_inFlightVersions[segment] == targetVersion) {
        _inFlightVersions[segment] = null;
      }
    }
  }

  // ============ Consumer: Player Loop ============
  Future<void> _startPlayer({
    required int epoch,
    required TtsPlaybackCoordinator coordinator,
    required int bookGen,
    required int sessionGen,
  }) async {
    if (_isPlayerRunning) return;
    _isPlayerRunning = true;
    _playerCompleter = Completer<void>();

    final audioPlayer = await _ensurePlayer();

    try {
      while (_isSessionActive(epoch, coordinator, bookGen, sessionGen)) {
        while (_buffer.isEmpty &&
            _isSessionActive(epoch, coordinator, bookGen, sessionGen)) {
          if (_prefetchExhausted) {
            if (_isSessionActive(epoch, coordinator, bookGen, sessionGen)) {
              _shouldStop = true;
              updateTtsState(TtsStateEnum.stopped);
              unawaited(
                coordinator.persistCurrentPosition(
                  expectedBookGeneration: bookGen,
                ),
              );
            }
            return;
          }
          await Future.delayed(_bufferPollInterval);
        }
        if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen)) break;

        final segment = _buffer.first;
        while (!segment.isReady &&
            _isSessionActive(epoch, coordinator, bookGen, sessionGen)) {
          await Future.delayed(_readyPollInterval);
        }
        if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen)) break;
        if (!segment.isReady) continue;

        final audioBytes = segment.audio;
        if (!segment.isSilent && (audioBytes == null || audioBytes.isEmpty)) {
          continue;
        }

        _buffer.removeAt(0);
        _currentSegment = segment;
        _currentVoiceText = segment.unit.text;

        await coordinator.onUnitStarted(
          segment.unit,
          expectedBookGeneration: bookGen,
          expectedSessionGeneration: sessionGen,
        );
        if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen)) break;

        if (segment.isSilent) {
          if (_silentDelay > Duration.zero) {
            await Future.delayed(_silentDelay);
          }
        } else {
          _playbackCompleter = Completer<void>();
          try {
            await audioPlayer.playBytes(audioBytes!);
            await _playbackCompleter!.future;
          } catch (e) {
            AnxLog.severe('Playback error: ${e.runtimeType}');
          }
          _playbackCompleter = null;
        }

        _currentSegment = null;

        // Advance playback cursor ONLY after this unit finishes speaking.
        if (_isSessionActive(epoch, coordinator, bookGen, sessionGen)) {
          final nextUnit = await coordinator.advance(
            notifyUnitStarted: false,
            expectedBookGeneration: bookGen,
            expectedSessionGeneration: sessionGen,
          );
          if (!_isSessionActive(epoch, coordinator, bookGen, sessionGen)) {
            break;
          }
          if (nextUnit == null) {
            _prefetchExhausted = true;
          } else if (_buffer.isEmpty) {
            // Non-background sources (PDF / WebView fallback) can only peek
            // within the currently loaded page/section. Now that `advance()`
            // moved the bridge onto the next page and returned its first
            // sentence, seed the buffer with `nextUnit` and re-anchor
            // prefetching at the new cursor so the rest of that page plays
            // continuously instead of stopping after page one.
            _bufferKeys.clear();
            final key = _segmentKey(nextUnit);
            _bufferKeys.add(key);
            _buffer.add(
              TtsSegment(
                unit: nextUnit,
                fetchVersion: _audioFetchVersion,
              ),
            );
            _prefetchCursor = coordinator.createPrefetchCursor();
            _prefetchNeedsCurrent = false;
            _prefetchExhausted = false;
            _prefetchEpoch++;
            _signalPrefetchWake();
          }
        }
      }
    } catch (e) {
      AnxLog.severe('Player loop error: ${e.runtimeType}');
      if (_speakEpoch == epoch && coordinator.bookGeneration == bookGen) {
        await _abortReaderPlayback();
      }
    } finally {
      if (_speakEpoch == epoch &&
          (!identical(_coordinator, coordinator) ||
              coordinator.bookGeneration != bookGen)) {
        _currentVoiceText = null;
        _currentSegment = null;
        updateTtsState(TtsStateEnum.stopped);
      }
      _isPlayerRunning = false;
      _playerCompleter?.complete();
      _playerCompleter = null;
    }
  }

  Future<void> _speakLegacy() async {
    final getHere = getHereFunction;
    final getNext = getNextTextFunction;
    if (getHere == null || getNext == null) {
      updateTtsState(TtsStateEnum.stopped);
      return;
    }
    await getHere();
    final audioPlayer = await _ensurePlayer();
    while (!_shouldStop) {
      final raw = await getNext();
      final text = raw?.toString() ?? '';
      if (text.isEmpty || _shouldStop) break;
      _currentVoiceText = text;
      final bytes = await _synthesize(text);
      if (_shouldStop) break;
      if (bytes.isEmpty) continue;
      _playbackCompleter = Completer<void>();
      await audioPlayer.playBytes(bytes);
      await _playbackCompleter!.future;
      _playbackCompleter = null;
    }
    if (!_shouldStop) {
      updateTtsState(TtsStateEnum.stopped);
    }
  }

  // ============ Public API ============
  @override
  Future<void> speak({String? content, bool syncToCurrent = true}) async {
    if (_isPlayerRunning || _isPrefetcherRunning) {
      await stop();
    }
    final epoch = ++_speakEpoch;
    _shouldStop = false;
    _readerCollectionFailures = 0;
    updateTtsState(TtsStateEnum.playing);

    final coordinator = _coordinator;
    if (coordinator == null) {
      await _speakLegacy();
      return;
    }

    final bookGen = coordinator.bookGeneration;

    try {
      if (syncToCurrent || coordinator.playbackCursor == null) {
        final initial = await coordinator.start();
        if (_shouldStop ||
            _speakEpoch != epoch ||
            !identical(_coordinator, coordinator) ||
            coordinator.bookGeneration != bookGen) {
          if (_speakEpoch == epoch &&
              (!identical(_coordinator, coordinator) ||
                  coordinator.bookGeneration != bookGen)) {
            _currentVoiceText = null;
            updateTtsState(TtsStateEnum.stopped);
          }
          return;
        }
        if (initial == null) {
          updateTtsState(TtsStateEnum.stopped);
          return;
        }
      }
    } on ReaderBridgeDisposedException {
      if (_speakEpoch == epoch && coordinator.bookGeneration == bookGen) {
        await _abortReaderPlayback();
      }
      return;
    } on ReaderBridgeTimeoutException {
      if (_speakEpoch == epoch && coordinator.bookGeneration == bookGen) {
        await _abortReaderPlayback();
      }
      return;
    } catch (e) {
      AnxLog.severe('Online TTS start failed: ${e.runtimeType}');
      if (_speakEpoch == epoch && coordinator.bookGeneration == bookGen) {
        await _abortReaderPlayback();
      }
      return;
    }

    if (_shouldStop ||
        _speakEpoch != epoch ||
        !identical(_coordinator, coordinator) ||
        coordinator.bookGeneration != bookGen) {
      return;
    }
    final sessionGen = coordinator.sessionGeneration;
    _prefetchCursor = coordinator.createPrefetchCursor();
    _prefetchNeedsCurrent = true;
    _prefetchExhausted = false;
    _prefetchBookGeneration = bookGen;
    _prefetchSessionGeneration = sessionGen;
    _prefetchSourceGeneration = coordinator.sourceGeneration;
    _prefetchEpoch++;

    unawaited(_startPrefetcher(
      epoch: epoch,
      coordinator: coordinator,
      bookGen: bookGen,
      sessionGen: sessionGen,
    ));
    await _startPlayer(
      epoch: epoch,
      coordinator: coordinator,
      bookGen: bookGen,
      sessionGen: sessionGen,
    );
  }

  @override
  Future<void> stop() async {
    _speakEpoch++;
    _prefetchEpoch++;
    _audioFetchVersion++;
    _shouldStop = true;
    _signalFetchVersionChanged();
    _signalPrefetchWake();
    updateTtsState(TtsStateEnum.stopped);

    final playing = _playbackCompleter;
    if (playing != null && !playing.isCompleted) playing.complete();

    await _prefetcherCompleter?.future;
    await _playerCompleter?.future;

    await _disposePlayer();
    _resetBuffer();
  }

  @override
  Future<void> pause() async {
    await _player?.pause();
    updateTtsState(TtsStateEnum.paused);
  }

  @override
  Future<void> resume() async {
    if (_player == null) {
      await speak(syncToCurrent: false);
      return;
    }
    await _player?.resume();
    updateTtsState(TtsStateEnum.playing);
  }

  Future<void> _moveAndRestart(
    Future<TtsSentenceUnit?> Function(TtsPlaybackCoordinator c) move,
    Function? legacyMove,
  ) async {
    await stop();
    final epoch = _speakEpoch;
    final coordinator = _coordinator;
    if (coordinator != null) {
      final bookGen = coordinator.bookGeneration;
      final moved = await move(coordinator);
      if (moved == null ||
          _speakEpoch != epoch ||
          !identical(_coordinator, coordinator) ||
          coordinator.bookGeneration != bookGen) {
        return;
      }
      await speak(syncToCurrent: false);
      return;
    }
    if (legacyMove != null) {
      await legacyMove();
      if (_speakEpoch != epoch) return;
      await speak(syncToCurrent: false);
    }
  }

  @override
  Future<void> prev() =>
      _moveAndRestart((c) => c.retreat(), getPrevTextFunction);

  @override
  Future<void> next() =>
      _moveAndRestart((c) => c.advance(), getNextTextFunction);

  @override
  Future<void> prevSection() =>
      _moveAndRestart((c) => c.jumpToSection(-1), getPrevTextFunction);

  @override
  Future<void> nextSection() =>
      _moveAndRestart((c) => c.jumpToSection(1), getNextTextFunction);

  @override
  Future<void> restart() async {
    await stop();
    await speak(syncToCurrent: false);
  }

  /// For testing a specific voice in settings.
  Future<void> speakWithVoice(String content, String voice) async {
    await stop();
    final audioPlayer = await _ensurePlayer();

    final bytes = await _synthesize(content, voice: voice);
    if (bytes.isNotEmpty) {
      await audioPlayer.playBytes(bytes);
    }
  }

  @override
  Future<void> dispose() async {
    await stop();
    isInit = false;
  }
}
