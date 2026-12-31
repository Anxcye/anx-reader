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
  int _prefetchSessionGeneration = -1;
  int _prefetchSourceGeneration = -1;
  bool _isPrefetcherRunning = false;
  Completer<void>? _prefetcherCompleter;

  // ============ Player State ============
  bool _isPlayerRunning = false;
  Completer<void>? _playerCompleter;
  Completer<void>? _playbackCompleter;

  // ============ Lifecycle ============
  TtsPlaybackCoordinator? _coordinator;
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
    _coordinator = null;
    getHereFunction = getCurrentText;
    getNextTextFunction = getNextText;
    getPrevTextFunction = getPrevText;
    isInit = true;
  }

  @override
  Future<void> initCoordinator(TtsPlaybackCoordinator coordinator) async {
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

  void _resetBuffer() {
    _buffer.clear();
    _bufferKeys.clear();
    _currentSegment = null;
    _currentVoiceText = null;
    _prefetchCursor = null;
    _prefetchNeedsCurrent = true;
    _prefetchExhausted = false;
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
    final signal = _fetchVersionChanged;
    _fetchVersionChanged = Completer<void>();
    if (!signal.isCompleted) signal.complete();
    AnxLog.info(
      'Cleared pending audio buffer - will re-fetch with new settings (version: $_audioFetchVersion)',
    );
  }

  void _syncPrefetchCursor(TtsPlaybackCoordinator coordinator) {
    if (_prefetchCursor == null ||
        _prefetchSessionGeneration != coordinator.sessionGeneration ||
        _prefetchSourceGeneration != coordinator.sourceGeneration) {
      _prefetchCursor = coordinator.createPrefetchCursor();
      _prefetchNeedsCurrent = _buffer.isEmpty && _currentSegment == null;
      _prefetchExhausted = false;
      _prefetchSessionGeneration = coordinator.sessionGeneration;
      _prefetchSourceGeneration = coordinator.sourceGeneration;
    }
  }

  // ============ Producer: Prefetcher Loop ============
  Future<void> _startPrefetcher() async {
    if (_isPrefetcherRunning) return;
    _isPrefetcherRunning = true;
    _prefetcherCompleter = Completer<void>();

    try {
      while (!_shouldStop) {
        final coordinator = _coordinator;
        if (coordinator == null) break;

        _syncPrefetchCursor(coordinator);

        // Re-fetch segments cleared by rate/pitch changes without stalling on
        // superseded in-flight requests from an earlier fetchVersion.
        final segmentsNeedingAudio = _buffer
            .where((s) =>
                !s.isReady &&
                !s.isSilent &&
                _inFlightVersions[s] != s.fetchVersion)
            .toList();
        if (segmentsNeedingAudio.isNotEmpty) {
          final versionSignal = _fetchVersionChanged.future;
          for (var i = 0; i < segmentsNeedingAudio.length; i += _batchSize) {
            if (_shouldStop) break;
            final batch =
                segmentsNeedingAudio.skip(i).take(_batchSize).toList();
            final futures = batch.map(_fetchAudioForSegment).toList();
            for (final f in futures) {
              unawaited(f);
            }
            await Future.any([Future.wait(futures), versionSignal]);
          }
          continue;
        }

        final neededCount = _bufferCapacity - _buffer.length;
        if (neededCount <= 0 || _prefetchExhausted) {
          await Future.delayed(_bufferPollInterval);
          continue;
        }

        final units = await _collectUnits(coordinator, neededCount);
        if (_shouldStop) break;

        if (units == null) {
          // Transient or fatal collection error; avoid marking exhausted.
          await Future.delayed(_bufferPollInterval * 2);
          continue;
        }
        if (units.isEmpty) {
          _prefetchExhausted = true;
          await Future.delayed(_bufferPollInterval * 2);
          continue;
        }

        // Enqueue placeholder segments in strict order with current version.
        final newSegments = <TtsSegment>[];
        for (final unit in units) {
          if (_shouldStop) break;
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
          if (_shouldStop) break;
          final batch = newSegments.skip(i).take(_batchSize).toList();
          final futures = batch.map(_fetchAudioForSegment).toList();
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
    updateTtsState(TtsStateEnum.stopped);
    final playing = _playbackCompleter;
    if (playing != null && !playing.isCompleted) playing.complete();
    try {
      await _player?.stop();
    } catch (_) {}
  }

  Future<List<TtsSentenceUnit>?> _collectUnits(
    TtsPlaybackCoordinator coordinator,
    int count,
  ) async {
    final prefetchCursor = _prefetchCursor;
    if (prefetchCursor == null) return const [];

    try {
      final includeCurrent = _prefetchNeedsCurrent;
      final units = await coordinator.peekNextFrom(
        prefetchCursor,
        count,
        includeCurrent: includeCurrent,
      );
      _readerCollectionFailures = 0;
      _prefetchSourceGeneration = coordinator.sourceGeneration;
      if (units.isNotEmpty) {
        _prefetchNeedsCurrent = false;
      }
      return units;
    } catch (e) {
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

  Future<void> _fetchAudioForSegment(TtsSegment segment) async {
    if (_shouldStop || segment.isReady) return;

    final targetVersion = segment.fetchVersion;
    if (_inFlightVersions[segment] == targetVersion) return;
    _inFlightVersions[segment] = targetVersion;

    try {
      for (var attempt = 0; attempt <= _maxRetries; attempt++) {
        if (_shouldStop || segment.isReady) return;
        if (segment.fetchVersion != targetVersion) return;

        try {
          final bytes = await _synthesize(segment.unit.text)
              .timeout(Duration(seconds: _fetchTimeoutSeconds));

          if (segment.fetchVersion != targetVersion) {
            AnxLog.info(
              'Audio fetch completed but version changed - discarding '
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
          if (segment.fetchVersion != targetVersion) return;
          AnxLog.severe(
            'Fetch timeout (attempt ${attempt + 1}/${_maxRetries + 1})',
          );
          if (attempt == _maxRetries && segment.fetchVersion == targetVersion) {
            segment.isSilent = true;
          }
        } catch (e) {
          if (segment.fetchVersion != targetVersion) return;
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
  Future<void> _startPlayer() async {
    if (_isPlayerRunning) return;
    _isPlayerRunning = true;
    _playerCompleter = Completer<void>();

    final audioPlayer = await _ensurePlayer();

    try {
      while (!_shouldStop) {
        while (_buffer.isEmpty && !_shouldStop) {
          if (_prefetchExhausted) {
            _shouldStop = true;
            updateTtsState(TtsStateEnum.stopped);
            unawaited(_coordinator?.persistCurrentPosition());
            return;
          }
          await Future.delayed(_bufferPollInterval);
        }
        if (_shouldStop) break;

        final segment = _buffer.first;
        while (!segment.isReady && !_shouldStop) {
          await Future.delayed(_readyPollInterval);
        }
        if (_shouldStop) break;
        if (!segment.isReady) continue;

        final audioBytes = segment.audio;
        if (!segment.isSilent && (audioBytes == null || audioBytes.isEmpty)) {
          continue;
        }

        _buffer.removeAt(0);
        _currentSegment = segment;
        _currentVoiceText = segment.unit.text;

        final coordinator = _coordinator;
        final sessionGen = coordinator?.sessionGeneration;
        if (coordinator != null) {
          await coordinator.onUnitStarted(segment.unit);
        }
        if (_shouldStop) break;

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
        if (!_shouldStop &&
            coordinator != null &&
            coordinator.sessionGeneration == sessionGen) {
          await coordinator.advance(notifyUnitStarted: false);
        }
      }
    } catch (e) {
      AnxLog.severe('Player loop error: ${e.runtimeType}');
      await _abortReaderPlayback();
    } finally {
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
    if (_shouldStop && (_isPlayerRunning || _isPrefetcherRunning)) {
      await stop();
    }
    _shouldStop = false;
    _readerCollectionFailures = 0;
    updateTtsState(TtsStateEnum.playing);

    final coordinator = _coordinator;
    if (coordinator == null) {
      await _speakLegacy();
      return;
    }

    try {
      if (syncToCurrent || coordinator.playbackCursor == null) {
        final initial = await coordinator.start();
        if (initial == null) {
          updateTtsState(TtsStateEnum.stopped);
          return;
        }
      }
    } on ReaderBridgeDisposedException {
      await _abortReaderPlayback();
      return;
    } on ReaderBridgeTimeoutException {
      await _abortReaderPlayback();
      return;
    } catch (e) {
      AnxLog.severe('Online TTS start failed: ${e.runtimeType}');
      await _abortReaderPlayback();
      return;
    }

    if (_shouldStop) return;
    _prefetchCursor = coordinator.createPrefetchCursor();
    _prefetchNeedsCurrent = true;
    _prefetchExhausted = false;
    _prefetchSessionGeneration = coordinator.sessionGeneration;
    _prefetchSourceGeneration = coordinator.sourceGeneration;

    unawaited(_startPrefetcher());
    await _startPlayer();
  }

  @override
  Future<void> stop() async {
    _shouldStop = true;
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
    final coordinator = _coordinator;
    if (coordinator != null) {
      final moved = await move(coordinator);
      if (moved == null) return;
      await speak(syncToCurrent: false);
      return;
    }
    if (legacyMove != null) {
      await legacyMove();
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
