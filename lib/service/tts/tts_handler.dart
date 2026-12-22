import 'package:anx_reader/utils/localization/current_l10n.dart';
import 'dart:async';

import 'package:anx_reader/utils/log/common.dart';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/models/tts_session_state.dart';
import 'package:anx_reader/service/tts/tts_ambient_audio.dart';
import 'package:anx_reader/service/tts/tts_factory.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';

class TtsHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  final TtsFactory _ttsFactory = TtsFactory();
  final TtsAmbientAudioService _ambient = TtsAmbientAudioService();

  static final TtsHandler _instance = TtsHandler._internal();

  factory TtsHandler() {
    return _instance;
  }

  TtsHandler._internal() {
    _initAudioSession();
    _attachTtsListeners();
  }

  BaseTts get tts => _ttsFactory.current;

  final ValueNotifier<TtsSessionState> sessionNotifier =
      ValueNotifier<TtsSessionState>(const TtsSessionState());

  Function? _getCurrentText;
  Function? _getNextText;
  Function? _getPrevText;
  BaseTts? _attachedTts;
  Timer? _sleepTimer;
  Book? _activeBook;

  Book? get activeBook => _activeBook;

  void _attachTtsListeners() {
    final current = tts;
    if (_attachedTts == current) return;
    _attachedTts?.ttsStateNotifier.removeListener(_onTtsEngineStateChanged);
    _attachedTts = current;
    current.ttsStateNotifier.addListener(_onTtsEngineStateChanged);
    current.onSentenceActive = _handleSentenceActive;
    current.onChapterBoundaryReached = _handleChapterBoundary;
    current.onBufferingChanged = _handleBufferingChanged;
    current.onError = _handleTtsError;
    _syncPrefsIntoSession();
  }

  void _syncPrefsIntoSession() {
    try {
      final style = Prefs().ttsHighlightStyle == 'underline'
          ? TtsHighlightStyle.underline
          : TtsHighlightStyle.background;
      final ambientPreset = Prefs().ttsAmbientPreset;
      final ambientVolume = Prefs().ttsAmbientVolume;
      unawaited(_ambient.setVolume(ambientVolume));
      sessionNotifier.value = sessionNotifier.value.copyWith(
        tapToRead: Prefs().ttsTapToRead,
        highlightStyle: style,
        wordHighlight: Prefs().ttsWordHighlight,
        rate: Prefs().ttsRate,
        ambientPreset: ambientPreset,
        ambientVolume: ambientVolume,
      );
    } catch (error, stackTrace) {
      AnxLog.warning(
          'Unable to synchronize TTS preferences', error, stackTrace);
    }
  }

  /// Binds the active book to the TTS session and restores any per-book
  /// voice/rate preference if enabled.
  Future<void> bindBook(Book book) async {
    _activeBook = book;
    sessionNotifier.value = sessionNotifier.value.copyWith(
      activeBookId: book.id,
      activeBookTitle: book.title,
      activeBookAuthor: book.author,
      activeBookCoverPath: book.coverFullPath,
    );

    try {
      if (!Prefs().ttsPerBookMemory) return;
      final profile = Prefs().getBookTtsProfile(book.id);
      if (profile == null) return;

      final savedService = profile['serviceId']?.toString() ?? '';
      final savedVoice = profile['voice']?.toString() ?? '';
      final savedRate = (profile['rate'] as num?)?.toDouble();

      if (savedService.isNotEmpty && savedService != Prefs().ttsService) {
        final provider = getTtsService(savedService).provider;
        if (provider.isConfigured) {
          await switchTtsType(savedService);
        }
      }
      if (savedVoice.isNotEmpty) {
        getTtsService(Prefs().ttsService).provider.setSelectedVoice(savedVoice);
      }
      if (savedRate != null && savedRate >= 0.2 && savedRate <= 2.5) {
        Prefs().ttsRate = savedRate;
        sessionNotifier.value = sessionNotifier.value.copyWith(rate: savedRate);
      }
    } catch (error, stackTrace) {
      AnxLog.warning('Unable to restore book TTS profile', error, stackTrace);
    }
  }

  void _persistBookProfile() {
    final bookId = _activeBook?.id ?? sessionNotifier.value.activeBookId;
    if (bookId == null) return;
    try {
      if (!Prefs().ttsPerBookMemory) return;
      final serviceId = Prefs().ttsService;
      final voice = getTtsService(serviceId).provider.getSelectedVoice();
      Prefs().saveBookTtsProfile(
        bookId,
        serviceId: serviceId,
        voice: voice,
        rate: Prefs().ttsRate,
      );
    } catch (error, stackTrace) {
      AnxLog.warning('Unable to save book TTS profile', error, stackTrace);
    }
  }

  void _handleBufferingChanged(bool isBuffering) {
    if (sessionNotifier.value.isBuffering == isBuffering) return;
    sessionNotifier.value = sessionNotifier.value.copyWith(
      isBuffering: isBuffering,
    );
  }

  void _handleTtsError(String message) {
    sessionNotifier.value = sessionNotifier.value.copyWith(
      isBuffering: false,
      errorMessage: message,
    );
    unawaited(_ambient.syncPlaybackState(false));
  }

  void clearError() {
    if (!sessionNotifier.value.hasError) return;
    sessionNotifier.value = sessionNotifier.value.copyWith(clearError: true);
  }

  Future<void> retryAfterError() async {
    clearError();
    await _activateMediaSession();
    tts.updateTtsState(TtsStateEnum.playing);
    await tts.restart();
  }

  Future<void> fallbackToSystemTts() async {
    clearError();
    await switchTtsType('system');
    await play();
  }

  Future<bool> _handleChapterBoundary(
      TtsSentenceDetail nextChapterFirst) async {
    if (sessionNotifier.value.sleepTimerMode ==
        TtsSleepTimerMode.endOfChapter) {
      cancelSleepTimer();
      AnxToast.show(currentL10n.readerTtsChapterFinished);
      unawaited(stop());
      return false;
    }
    return true;
  }

  void _onTtsEngineStateChanged() {
    final nextState = tts.ttsStateNotifier.value;
    unawaited(_ambient.syncPlaybackState(nextState == TtsStateEnum.playing));
    if (nextState == TtsStateEnum.stopped) {
      sessionNotifier.value = sessionNotifier.value.copyWith(
        state: TtsStateEnum.stopped,
        isFollowing: true,
        isBuffering: false,
      );
    } else {
      sessionNotifier.value = sessionNotifier.value.copyWith(state: nextState);
    }
  }

  Future<bool> _handleSentenceActive(TtsSentenceDetail detail) async {
    if (detail.chapterChanged &&
        sessionNotifier.value.sleepTimerMode ==
            TtsSleepTimerMode.endOfChapter) {
      cancelSleepTimer();
      AnxToast.show(currentL10n.readerTtsChapterFinished);
      unawaited(stop());
      return false;
    }

    final resolvedChapter = detail.chapterTitle.isNotEmpty
        ? detail.chapterTitle
        : (epubPlayerKey.currentState?.chapterTitle ??
            sessionNotifier.value.chapterTitle);

    final chapterUpdated = resolvedChapter.isNotEmpty &&
        resolvedChapter != sessionNotifier.value.chapterTitle;

    sessionNotifier.value = sessionNotifier.value.copyWith(
      state: TtsStateEnum.playing,
      currentText: detail.text,
      prevText: detail.prevText,
      nextText: detail.nextText,
      currentCfi: detail.cfi,
      chapterTitle: resolvedChapter,
      sentenceIndex: detail.sentenceIndex,
      totalSentences: detail.totalSentences > 0
          ? detail.totalSentences
          : sessionNotifier.value.totalSentences,
      isBuffering: false,
      clearError: true,
    );

    if (chapterUpdated) {
      _updateMediaItem(chapterTitleOverride: resolvedChapter);
    }
    return true;
  }

  Future<void> init(Function getCurrentText, Function getNextText,
      Function getPrevText) async {
    _getCurrentText = getCurrentText;
    _getNextText = getNextText;
    _getPrevText = getPrevText;
    final playerBook = epubPlayerKey.currentState?.book;
    if (playerBook != null && _activeBook?.id != playerBook.id) {
      await bindBook(playerBook);
    }
    _attachTtsListeners();
    await tts.init(getCurrentText, getNextText, getPrevText);
  }

  Future<void> switchTtsType(String serviceId) async {
    await _ttsFactory.switchTtsType(serviceId);
    _attachTtsListeners();
    clearError();
    _persistBookProfile();
    if (_getCurrentText != null &&
        _getNextText != null &&
        _getPrevText != null) {
      await tts.init(_getCurrentText!, _getNextText!, _getPrevText!);
    }
  }

  /// Switches service + voice smoothly and immediately restarts the current
  /// sentence if playback is active.
  Future<void> selectServiceAndVoice(
      String serviceId, String voiceShortName) async {
    final wasPlaying = isPlaying;
    if (Prefs().ttsService != serviceId) {
      await switchTtsType(serviceId);
    }
    getTtsService(serviceId).provider.setSelectedVoice(voiceShortName);
    _persistBookProfile();
    clearError();
    if (wasPlaying) {
      await tts.restart();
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
      if (!event.begin) {
        switch (event.type) {
          case AudioInterruptionType.pause:
          case AudioInterruptionType.duck:
            if (!tts.isPlaying && sessionNotifier.value.isPaused) {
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

  Future<void> _activateMediaSession({String? chapterTitleOverride}) async {
    final session = await AudioSession.instance;
    await session.setActive(true);
    _updateMediaItem(chapterTitleOverride: chapterTitleOverride);
    playbackState.add(playbackState.value.copyWith(
      controls: [
        MediaControl.skipToPrevious,
        MediaControl.pause,
        MediaControl.stop,
        MediaControl.skipToNext,
      ],
      processingState: AudioProcessingState.ready,
      playing: true,
      queueIndex: 0,
      updatePosition: Duration.zero,
      bufferedPosition: Duration.zero,
    ));
  }

  void _updateMediaItem({String? chapterTitleOverride}) {
    final player = epubPlayerKey.currentState;
    final book = player?.book ?? _activeBook;
    if (book == null) return;
    final title = (chapterTitleOverride?.isNotEmpty ?? false)
        ? chapterTitleOverride!
        : (player?.chapterTitle ?? sessionNotifier.value.chapterTitle);
    final item = MediaItem(
      id: title.isNotEmpty ? title : book.title,
      title: title.isNotEmpty ? title : book.title,
      album: book.title,
      artist: book.author,
      duration: const Duration(milliseconds: -1),
      artUri: Uri.tryParse('file://${book.coverFullPath}'),
    );
    queue.add([item]);
    mediaItem.add(item);
  }

  @override
  Future<void> play() async {
    _attachTtsListeners();
    clearError();
    await _activateMediaSession();
    final ambient = sessionNotifier.value.ambientPreset;
    if (ambient != 'off') {
      unawaited(_ambient.setPreset(ambient, isSpeaking: true));
    }
    if (tts.ttsStateNotifier.value == TtsStateEnum.paused) {
      tts.updateTtsState(TtsStateEnum.playing);
      await tts.resume();
    } else {
      sessionNotifier.value = sessionNotifier.value.copyWith(isFollowing: true);
      tts.updateTtsState(TtsStateEnum.playing);
      await tts.speak();
    }
  }

  Future<void> startFromCfi(String cfi) async {
    _attachTtsListeners();
    clearError();
    await _activateMediaSession();
    sessionNotifier.value = sessionNotifier.value.copyWith(isFollowing: true);
    tts.updateTtsState(TtsStateEnum.playing);
    await tts.speakFromCfi(cfi);
  }

  Future<void> startFromCurrentPage() async {
    _attachTtsListeners();
    clearError();
    await _activateMediaSession();
    sessionNotifier.value = sessionNotifier.value.copyWith(isFollowing: true);
    await epubPlayerKey.currentState?.ttsSetAutoFollow(true);
    tts.updateTtsState(TtsStateEnum.playing);
    await tts.speakFromCurrentView();
  }

  void notifyUserBrowsedAway() {
    final current = sessionNotifier.value;
    if (!current.isActive || !current.isFollowing) return;
    sessionNotifier.value = current.copyWith(isFollowing: false);
  }

  Future<void> snapToCurrentPosition() async {
    await epubPlayerKey.currentState?.ttsSnapToCurrent();
    sessionNotifier.value = sessionNotifier.value.copyWith(isFollowing: true);
  }

  @override
  Future<void> pause() async {
    playbackState.add(playbackState.value.copyWith(
      controls: [MediaControl.play, MediaControl.stop],
      queueIndex: queue.value.isNotEmpty ? 0 : null,
      processingState: AudioProcessingState.ready,
      playing: false,
    ));

    unawaited(_ambient.syncPlaybackState(false));
    await tts.pause();
    tts.updateTtsState(TtsStateEnum.paused);
  }

  @override
  Future<void> stop() async {
    cancelSleepTimer();
    unawaited(_ambient.stop());
    playbackState.add(playbackState.value.copyWith(
      controls: [],
      queueIndex: null,
      processingState: AudioProcessingState.idle,
      playing: false,
    ));

    tts.updateTtsState(TtsStateEnum.stopped);
    await tts.stop();
    epubPlayerKey.currentState?.ttsStop();
    sessionNotifier.value = sessionNotifier.value.copyWith(
      state: TtsStateEnum.stopped,
      currentText: '',
      prevText: '',
      nextText: '',
      clearCfi: true,
      clearError: true,
      isBuffering: false,
      isFollowing: true,
    );
  }

  // ============ Ambient Background Sound ============

  Future<void> setAmbientPreset(String presetId) async {
    Prefs().ttsAmbientPreset = presetId;
    sessionNotifier.value =
        sessionNotifier.value.copyWith(ambientPreset: presetId);
    await _ambient.setPreset(presetId, isSpeaking: isPlaying);
  }

  Future<void> setAmbientVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    Prefs().ttsAmbientVolume = clamped;
    sessionNotifier.value =
        sessionNotifier.value.copyWith(ambientVolume: clamped);
    await _ambient.setVolume(clamped);
  }

  // ============ Persistent Sleep Timer ============

  void setSleepTimerMinutes(int minutes) {
    _sleepTimer?.cancel();
    if (minutes <= 0) {
      cancelSleepTimer();
      return;
    }
    var remaining = Duration(minutes: minutes);
    sessionNotifier.value = sessionNotifier.value.copyWith(
      sleepTimerMode: TtsSleepTimerMode.minutes,
      sleepTimerMinutes: minutes,
      sleepRemaining: remaining,
    );
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (remaining.inSeconds <= 1) {
        timer.cancel();
        _sleepTimer = null;
        sessionNotifier.value = sessionNotifier.value.copyWith(
          sleepTimerMode: TtsSleepTimerMode.off,
          sleepTimerMinutes: 0,
          sleepRemaining: Duration.zero,
        );
        AnxToast.show(currentL10n.readerTtsTimerFinished);
        unawaited(stop());
        return;
      }
      remaining -= const Duration(seconds: 1);
      sessionNotifier.value = sessionNotifier.value.copyWith(
        sleepRemaining: remaining,
      );
    });
  }

  void setSleepTimerEndOfChapter() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    sessionNotifier.value = sessionNotifier.value.copyWith(
      sleepTimerMode: TtsSleepTimerMode.endOfChapter,
      sleepTimerMinutes: 0,
      sleepRemaining: Duration.zero,
    );
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    if (sessionNotifier.value.sleepTimerMode != TtsSleepTimerMode.off ||
        sessionNotifier.value.sleepTimerMinutes != 0 ||
        sessionNotifier.value.sleepRemaining != Duration.zero) {
      sessionNotifier.value = sessionNotifier.value.copyWith(
        sleepTimerMode: TtsSleepTimerMode.off,
        sleepTimerMinutes: 0,
        sleepRemaining: Duration.zero,
      );
    }
  }

  // ============ Visual & Tap-to-Read Controls ============

  Future<void> setTapToRead(bool enabled) async {
    Prefs().ttsTapToRead = enabled;
    sessionNotifier.value = sessionNotifier.value.copyWith(tapToRead: enabled);
    await epubPlayerKey.currentState?.ttsSetTapToRead(enabled);
  }

  Future<void> setHighlightStyle(TtsHighlightStyle style) async {
    Prefs().ttsHighlightStyle = style.name;
    sessionNotifier.value =
        sessionNotifier.value.copyWith(highlightStyle: style);
    await epubPlayerKey.currentState?.syncTtsVisualOptions();
  }

  Future<void> setWordHighlight(bool enabled) async {
    Prefs().ttsWordHighlight = enabled;
    sessionNotifier.value =
        sessionNotifier.value.copyWith(wordHighlight: enabled);
    await epubPlayerKey.currentState?.syncTtsVisualOptions();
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
    _attachTtsListeners();
    clearError();
    await _activateMediaSession();
    sessionNotifier.value = sessionNotifier.value.copyWith(isFollowing: true);
    await epubPlayerKey.currentState?.ttsSetAutoFollow(true);
    await tts.prev();
  }

  Future<void> playNext() async {
    _attachTtsListeners();
    clearError();
    await _activateMediaSession();
    sessionNotifier.value = sessionNotifier.value.copyWith(isFollowing: true);
    await epubPlayerKey.currentState?.ttsSetAutoFollow(true);
    await tts.next();
  }

  Future<void> playNextChapter() async {
    _attachTtsListeners();
    clearError();
    await _activateMediaSession();
    sessionNotifier.value = sessionNotifier.value.copyWith(isFollowing: true);
    await epubPlayerKey.currentState?.ttsSetAutoFollow(true);
    await tts.nextSection();
  }

  Future<void> playPrevChapter() async {
    _attachTtsListeners();
    clearError();
    await _activateMediaSession();
    sessionNotifier.value = sessionNotifier.value.copyWith(isFollowing: true);
    await epubPlayerKey.currentState?.ttsSetAutoFollow(true);
    await tts.prevSection();
  }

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
    sessionNotifier.value = sessionNotifier.value.copyWith(rate: rate);
    _persistBookProfile();
  }

  double get rate => tts.rate;
}
