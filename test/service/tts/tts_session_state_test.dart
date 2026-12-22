import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/models/tts_session_state.dart';
import 'package:anx_reader/service/tts/online_tts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('TtsSentenceDetail parses valid JS payload and rejects empty text', () {
    final parsed = TtsSentenceDetail.fromDynamic({
      'text': '安全边际是价值投资的基石。',
      'cfi': 'epubcfi(/6/8!/4/2/1:0)',
      'prevText': '上一句内容',
      'nextText': '下一句内容',
      'chapterTitle': '第20章 安全边际',
      'chapterChanged': true,
      'sentenceIndex': 5,
    });

    expect(parsed, isNotNull);
    expect(parsed!.text, '安全边际是价值投资的基石。');
    expect(parsed.cfi, 'epubcfi(/6/8!/4/2/1:0)');
    expect(parsed.prevText, '上一句内容');
    expect(parsed.nextText, '下一句内容');
    expect(parsed.chapterTitle, '第20章 安全边际');
    expect(parsed.chapterChanged, isTrue);
    expect(parsed.sentenceIndex, 5);

    expect(TtsSentenceDetail.fromDynamic({'text': '   '}), isNull);
    expect(TtsSentenceDetail.fromDynamic(null), isNull);
  });

  test('TtsSessionState formats sleep timer badges and tracks free-browse', () {
    const initial = TtsSessionState();
    expect(initial.isActive, isFalse);
    expect(initial.isFollowing, isTrue);
    expect(initial.sleepTimerBadgeLabel, isEmpty);

    final playingWithTimer = initial.copyWith(
      state: TtsStateEnum.playing,
      currentText: '股市短期是投票机，长期是称重机。',
      sleepTimerMode: TtsSleepTimerMode.minutes,
      sleepRemaining: const Duration(minutes: 14, seconds: 5),
      isFollowing: false,
    );
    expect(playingWithTimer.isActive, isTrue);
    expect(playingWithTimer.isPlaying, isTrue);
    expect(playingWithTimer.isFollowing, isFalse);
    expect(playingWithTimer.sleepTimerBadgeLabel, '14:05');

    final endOfChapter = playingWithTimer.copyWith(
      sleepTimerMode: TtsSleepTimerMode.endOfChapter,
      sleepTimerMinutes: 0,
    );
    expect(endOfChapter.sleepTimerBadgeLabel, 'End of chapter');
    expect(endOfChapter.sleepTimerBadgeLabelFor('本章末'), '本章末');
    expect(endOfChapter.sleepTimerMinutes, 0);
  });

  test('OnlineTts.computePrefetchParams avoids re-peeking buffered sentences',
      () {
    // Initial empty fetch includes current sentence starting at offset 1.
    final initial = OnlineTts.computePrefetchParams(
      bufferLength: 0,
      hasCurrentSegment: false,
    );
    expect(initial.includeCurrent, isTrue);
    expect(initial.offset, 1);

    // Steady state: 1 playing segment + 9 buffered -> peek at offset 10.
    final rolling = OnlineTts.computePrefetchParams(
      bufferLength: 9,
      hasCurrentSegment: true,
    );
    expect(rolling.includeCurrent, isFalse);
    expect(rolling.offset, 10);

    // Single remaining buffered item -> peek at offset 2.
    final tail = OnlineTts.computePrefetchParams(
      bufferLength: 1,
      hasCurrentSegment: true,
    );
    expect(tail.includeCurrent, isFalse);
    expect(tail.offset, 2);
  });
}
