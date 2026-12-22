import 'package:anx_reader/service/tts/base_tts.dart';

enum TtsSleepTimerMode { off, minutes, endOfChapter }

enum TtsHighlightStyle { background, underline }

class TtsSentenceDetail {
  const TtsSentenceDetail({
    required this.text,
    this.cfi,
    this.prevText = '',
    this.nextText = '',
    this.chapterTitle = '',
    this.chapterChanged = false,
    this.sentenceIndex = 0,
    this.totalSentences = 0,
  });

  final String text;
  final String? cfi;
  final String prevText;
  final String nextText;
  final String chapterTitle;
  final bool chapterChanged;
  final int sentenceIndex;
  final int totalSentences;

  bool get isEmpty => text.trim().isEmpty;

  static TtsSentenceDetail? fromDynamic(dynamic raw) {
    if (raw is! Map) return null;
    final text = raw['text']?.toString() ?? '';
    if (text.trim().isEmpty) return null;
    return TtsSentenceDetail(
      text: text,
      cfi: raw['cfi']?.toString(),
      prevText: raw['prevText']?.toString() ?? '',
      nextText: raw['nextText']?.toString() ?? '',
      chapterTitle: raw['chapterTitle']?.toString() ?? '',
      chapterChanged: raw['chapterChanged'] == true,
      sentenceIndex: (raw['sentenceIndex'] as num?)?.toInt() ?? 0,
      totalSentences: (raw['totalSentences'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Lightweight entry representing one sentence in the current chapter, used by
/// the full-chapter scrollable transcript in `TtsImmersivePage`.
class TtsChapterSentence {
  const TtsChapterSentence({
    required this.index,
    required this.text,
    this.cfi,
  });

  final int index;
  final String text;
  final String? cfi;

  static TtsChapterSentence? fromDynamic(dynamic raw) {
    if (raw is! Map) return null;
    final text = raw['text']?.toString() ?? '';
    if (text.trim().isEmpty) return null;
    return TtsChapterSentence(
      index: (raw['index'] as num?)?.toInt() ?? 0,
      text: text,
      cfi: raw['cfi']?.toString(),
    );
  }
}

class TtsSessionState {
  const TtsSessionState({
    this.state = TtsStateEnum.stopped,
    this.currentText = '',
    this.prevText = '',
    this.nextText = '',
    this.currentCfi,
    this.chapterTitle = '',
    this.sentenceIndex = 0,
    this.totalSentences = 0,
    this.isFollowing = true,
    this.tapToRead = false,
    this.sleepTimerMode = TtsSleepTimerMode.off,
    this.sleepTimerMinutes = 0,
    this.sleepRemaining = Duration.zero,
    this.highlightStyle = TtsHighlightStyle.background,
    this.wordHighlight = true,
    this.rate = 0.6,
    this.isBuffering = false,
    this.errorMessage,
    this.activeBookId,
    this.activeBookTitle = '',
    this.activeBookAuthor = '',
    this.activeBookCoverPath = '',
    this.ambientPreset = 'off',
    this.ambientVolume = 0.22,
  });

  final TtsStateEnum state;
  final String currentText;
  final String prevText;
  final String nextText;
  final String? currentCfi;
  final String chapterTitle;
  final int sentenceIndex;
  final int totalSentences;
  final bool isFollowing;
  final bool tapToRead;
  final TtsSleepTimerMode sleepTimerMode;
  final int sleepTimerMinutes;
  final Duration sleepRemaining;
  final TtsHighlightStyle highlightStyle;
  final bool wordHighlight;
  final double rate;
  final bool isBuffering;
  final String? errorMessage;
  final int? activeBookId;
  final String activeBookTitle;
  final String activeBookAuthor;
  final String activeBookCoverPath;
  final String ambientPreset;
  final double ambientVolume;

  bool get isPlaying => state == TtsStateEnum.playing;
  bool get isPaused => state == TtsStateEnum.paused;
  bool get isActive => isPlaying || isPaused;
  bool get hasError => errorMessage != null && errorMessage!.trim().isNotEmpty;

  /// Locale-neutral fallback for non-UI consumers.
  String get sleepTimerBadgeLabel => sleepTimerBadgeLabelFor('End of chapter');

  String sleepTimerBadgeLabelFor(String endOfChapterLabel) {
    switch (sleepTimerMode) {
      case TtsSleepTimerMode.off:
        return '';
      case TtsSleepTimerMode.endOfChapter:
        return endOfChapterLabel;
      case TtsSleepTimerMode.minutes:
        final totalSecs = sleepRemaining.inSeconds;
        if (totalSecs <= 0) return '';
        final mins = totalSecs ~/ 60;
        final secs = totalSecs % 60;
        if (mins >= 1) {
          return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
        }
        return '00:${secs.toString().padLeft(2, '0')}';
    }
  }

  TtsSessionState copyWith({
    TtsStateEnum? state,
    String? currentText,
    String? prevText,
    String? nextText,
    String? currentCfi,
    bool clearCfi = false,
    String? chapterTitle,
    int? sentenceIndex,
    int? totalSentences,
    bool? isFollowing,
    bool? tapToRead,
    TtsSleepTimerMode? sleepTimerMode,
    int? sleepTimerMinutes,
    Duration? sleepRemaining,
    TtsHighlightStyle? highlightStyle,
    bool? wordHighlight,
    double? rate,
    bool? isBuffering,
    String? errorMessage,
    bool clearError = false,
    int? activeBookId,
    bool clearBook = false,
    String? activeBookTitle,
    String? activeBookAuthor,
    String? activeBookCoverPath,
    String? ambientPreset,
    double? ambientVolume,
  }) =>
      TtsSessionState(
        state: state ?? this.state,
        currentText: currentText ?? this.currentText,
        prevText: prevText ?? this.prevText,
        nextText: nextText ?? this.nextText,
        currentCfi: clearCfi ? null : (currentCfi ?? this.currentCfi),
        chapterTitle: chapterTitle ?? this.chapterTitle,
        sentenceIndex: sentenceIndex ?? this.sentenceIndex,
        totalSentences: totalSentences ?? this.totalSentences,
        isFollowing: isFollowing ?? this.isFollowing,
        tapToRead: tapToRead ?? this.tapToRead,
        sleepTimerMode: sleepTimerMode ?? this.sleepTimerMode,
        sleepTimerMinutes: sleepTimerMinutes ?? this.sleepTimerMinutes,
        sleepRemaining: sleepRemaining ?? this.sleepRemaining,
        highlightStyle: highlightStyle ?? this.highlightStyle,
        wordHighlight: wordHighlight ?? this.wordHighlight,
        rate: rate ?? this.rate,
        isBuffering: isBuffering ?? this.isBuffering,
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
        activeBookId: clearBook ? null : (activeBookId ?? this.activeBookId),
        activeBookTitle:
            clearBook ? '' : (activeBookTitle ?? this.activeBookTitle),
        activeBookAuthor:
            clearBook ? '' : (activeBookAuthor ?? this.activeBookAuthor),
        activeBookCoverPath:
            clearBook ? '' : (activeBookCoverPath ?? this.activeBookCoverPath),
        ambientPreset: ambientPreset ?? this.ambientPreset,
        ambientVolume: ambientVolume ?? this.ambientVolume,
      );
}
