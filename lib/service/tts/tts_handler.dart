import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/reader_bridge/typed_reader_bridge.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/tts_factory.dart';
import 'package:anx_reader/service/tts/tts_playback_coordinator.dart';
import 'package:anx_reader/service/tts/tts_text_source.dart';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';

class TtsHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  final TtsFactory _ttsFactory = TtsFactory();
  final TtsPlaybackCoordinator coordinator = TtsPlaybackCoordinator.instance;

  static final TtsHandler _instance = TtsHandler._internal();

  factory TtsHandler() {
    return _instance;
  }

  TtsHandler._internal() {
    coordinator.configureCallbacks(
      onPersistProgress: _persistLastReadPosition,
      onMediaItemUpdate: _publishMediaItem,
    );
    _initAudioSession();
  }

  BaseTts get tts => _ttsFactory.current;

  Function? _getCurrentText;
  Function? _getNextText;
  Function? _getPrevText;
  int _initGeneration = 0;

  Future<void> _persistLastReadPosition(
    TtsBookContext book,
    TtsSentenceUnit unit,
  ) async {
    final cfi = unit.cfi;
    if (book.bookId == -1 || cfi == null || cfi.isEmpty) return;
    await bookDao.updateLastReadPosition(book.bookId, cfi);
  }

  void _publishMediaItem(TtsBookContext book, String chapterTitle) {
    final effectiveTitle = chapterTitle.isNotEmpty ? chapterTitle : book.title;
    final item = MediaItem(
      id: '${book.bookId}:$effectiveTitle',
      title: effectiveTitle,
      album: book.title,
      artist: book.author,
      // Use -1 to tell system not to render a progress bar.
      duration: const Duration(milliseconds: -1),
      artUri: book.coverFullPath.isNotEmpty
          ? Uri.tryParse('file://${book.coverFullPath}')
          : null,
    );
    queue.add([item]);
    mediaItem.add(item);
  }

  Future<void> init(Function getCurrentText, Function getNextText,
      Function getPrevText) async {
    _getCurrentText = getCurrentText;
    _getNextText = getNextText;
    _getPrevText = getPrevText;
    await tts.init(getCurrentText, getNextText, getPrevText);
  }

  /// Configures the [TtsPlaybackCoordinator] with a pure-Dart text source when
  /// enabled and supported (falling back silently to WebView on PDF or errors),
  /// and binds the active TTS backend without referencing `epubPlayerKey`.
  Future<void> initForBook({
    required TtsBookContext book,
    required TypedReaderBridge? Function() bridgeProvider,
    String Function()? chapterTitleProvider,
    BookContentEngine? engine,
  }) async {
    final initGen = ++_initGeneration;
    final sources = TtsPlaybackCoordinator.createTextSources(
      book: book,
      bridgeProvider: bridgeProvider,
      chapterTitleProvider: chapterTitleProvider,
      engine: engine,
    );
    await coordinator.configureSession(
      book: book,
      primarySource: sources.primary,
      fallbackSource: sources.fallback,
    );
    if (initGen != _initGeneration) return;
    await tts.initCoordinator(coordinator);
  }

  Future<void> switchTtsType(String serviceId) async {
    await _ttsFactory.switchTtsType(serviceId);
    if (coordinator.hasConfiguredBook) {
      await tts.initCoordinator(coordinator);
    } else if (_getCurrentText != null &&
        _getNextText != null &&
        _getPrevText != null) {
      await tts.init(_getCurrentText!, _getNextText!, _getPrevText!);
    }
  }

  Future<void> _initAudioSession() async {
    final session = await AudioSession.instance;

    final allowMix = Prefs().allowMixWithOtherAudio;

    await session.configure(AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playback,
      avAudioSessionCategoryOptions: allowMix
          ? AVAudioSessionCategoryOptions.mixWithOthers
          : AVAudioSessionCategoryOptions.none,
      avAudioSessionMode: AVAudioSessionMode.spokenAudio,
    ));
    session.interruptionEventStream.listen((event) {
      if (event.begin) {
        // if (tts.isPlaying) {
        //   pause();
        // }
      } else {
        switch (event.type) {
          case AudioInterruptionType.pause:
          case AudioInterruptionType.duck:
            if (!tts.isPlaying) {
              play();
            }
            break;
          case AudioInterruptionType.unknown:
            break;
        }
      }
    });
    session.becomingNoisyEventStream.listen((_) {
      if (tts.isPlaying) pause();
    });
  }

  @override
  Future<void> play() async {
    final session = await AudioSession.instance;
    if (await session.setActive(true)) {
      playbackState.add(playbackState.value.copyWith(
        controls: [MediaControl.pause, MediaControl.stop],
        processingState: AudioProcessingState.ready,
        playing: true,
      ));
    }

    final book = coordinator.currentBook;
    if (book != null) {
      _publishMediaItem(book, coordinator.currentChapterTitle);
    }

    playbackState.add(playbackState.value.copyWith(
      controls: [
        MediaControl.skipToPrevious,
        MediaControl.pause,
        MediaControl.stop,
        MediaControl.skipToNext,
      ],
      processingState: AudioProcessingState.ready,
      playing: true,
      queueIndex: queue.value.isNotEmpty ? 0 : null,
      updatePosition: Duration.zero,
      bufferedPosition: Duration.zero,
    ));
    if (tts.ttsStateNotifier.value == TtsStateEnum.paused) {
      tts.updateTtsState(TtsStateEnum.playing);
      await tts.resume();
    } else {
      tts.updateTtsState(TtsStateEnum.playing);
      await tts.speak();
    }
  }

  @override
  Future<void> pause() async {
    playbackState.add(playbackState.value.copyWith(
      controls: [MediaControl.play, MediaControl.stop],
      queueIndex: queue.value.isNotEmpty ? 0 : null,
      processingState: AudioProcessingState.ready,
      playing: false,
    ));

    await tts.pause();
    tts.updateTtsState(TtsStateEnum.paused);
    await coordinator.onPaused();
  }

  @override
  Future<void> stop() async {
    playbackState.add(playbackState.value.copyWith(
      controls: [],
      queueIndex: null,
      processingState: AudioProcessingState.idle,
      playing: false,
    ));

    tts.updateTtsState(TtsStateEnum.stopped);
    await tts.stop();
    await coordinator.onStopped();
  }

  @override
  Future<void> skipToNext() async {
    await playNext();
  }

  @override
  Future<void> skipToPrevious() async {
    await playPrevious();
  }

  Future<void> playPrevious() async {
    await tts.prev();
  }

  Future<void> playNext() async {
    await tts.next();
  }

  Future<void> playPreviousSection() async {
    await tts.prevSection();
  }

  Future<void> playNextSection() async {
    await tts.nextSection();
  }

  Future<bool> locateCurrentPosition() {
    return coordinator.locateCurrentPosition();
  }

  Future<bool> syncCurrentPositionIfFollowing() {
    return coordinator.syncCurrentPositionIfFollowing();
  }

  ValueNotifier<TtsSentenceUnit?> get currentUnitNotifier =>
      coordinator.currentUnitNotifier;

  ValueNotifier<bool> get isFollowingNotifier =>
      coordinator.isFollowingNotifier;

  ValueNotifier<TtsStateEnum> get ttsStateNotifier => tts.ttsStateNotifier;

  bool get isPlaying => tts.isPlaying;

  set volume(double volume) {
    tts.volume = volume;
  }

  double get volume => tts.volume;

  set pitch(double pitch) {
    tts.pitch = pitch;
  }

  double get pitch => tts.pitch;

  set rate(double rate) {
    tts.rate = rate;
  }

  double get rate => tts.rate;
}
