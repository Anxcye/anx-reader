import 'dart:async';
import 'dart:typed_data';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/reader_bridge/typed_reader_bridge.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/dart_tts_text_source.dart';
import 'package:anx_reader/service/tts/online_tts.dart';
import 'package:anx_reader/service/tts/tts_playback_coordinator.dart';
import 'package:anx_reader/service/tts/tts_text_source.dart';
import 'package:anx_reader/service/tts/webview_tts_text_source.dart';
import 'package:anx_reader/utils/webView/epub_webview_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTtsTextSource implements TtsTextSource {
  _FakeTtsTextSource(
    this.chapters, {
    this.isBackgroundSafe = true,
    this.throwOnSeek,
  });

  final List<List<TtsSentenceUnit>> chapters;
  @override
  final bool isBackgroundSafe;
  Object? throwOnSeek;
  Object? throwOnPeek;

  int peekCalls = 0;

  @override
  Future<TtsCursor> seekToCfi(String? cfi) async {
    final err = throwOnSeek;
    if (err != null) throw err;
    for (final chapter in chapters) {
      for (final unit in chapter) {
        if (cfi != null && unit.cfi == cfi) {
          return TtsCursor(
            spineIndex: unit.spineIndex,
            sentenceIndex: unit.sentenceIndex,
            cfi: unit.cfi,
            chapterTitle: unit.chapterTitle,
          );
        }
      }
    }
    final first = chapters.first.first;
    return TtsCursor(
      spineIndex: first.spineIndex,
      sentenceIndex: first.sentenceIndex,
      cfi: first.cfi,
      chapterTitle: first.chapterTitle,
    );
  }

  @override
  Future<TtsSentenceUnit?> current(TtsCursor cursor) async {
    if (cursor.spineIndex < 0 || cursor.spineIndex >= chapters.length) {
      return null;
    }
    final chapter = chapters[cursor.spineIndex];
    if (cursor.sentenceIndex < 0 || cursor.sentenceIndex >= chapter.length) {
      return null;
    }
    return chapter[cursor.sentenceIndex];
  }

  @override
  Future<List<TtsSentenceUnit>> peekNext(
    TtsCursor cursor,
    int count, {
    bool includeCurrent = false,
  }) async {
    peekCalls++;
    final err = throwOnPeek;
    if (err != null) throw err;

    final out = <TtsSentenceUnit>[];
    var sIdx = cursor.spineIndex;
    var sentIdx = includeCurrent ? cursor.sentenceIndex : cursor.sentenceIndex + 1;
    while (out.length < count && sIdx < chapters.length) {
      final chapter = chapters[sIdx];
      while (out.length < count && sentIdx < chapter.length) {
        out.add(chapter[sentIdx]);
        sentIdx++;
      }
      sIdx++;
      sentIdx = 0;
    }
    return out;
  }

  @override
  Future<TtsSentenceUnit?> advance(TtsCursor cursor) async {
    var sIdx = cursor.spineIndex;
    var sentIdx = cursor.sentenceIndex + 1;
    while (sIdx < chapters.length) {
      final chapter = chapters[sIdx];
      if (sentIdx < chapter.length) {
        final unit = chapter[sentIdx];
        cursor
          ..spineIndex = unit.spineIndex
          ..sentenceIndex = unit.sentenceIndex
          ..cfi = unit.cfi
          ..chapterTitle = unit.chapterTitle;
        return unit;
      }
      sIdx++;
      sentIdx = 0;
    }
    return null;
  }

  @override
  Future<TtsSentenceUnit?> retreat(TtsCursor cursor) async {
    var sIdx = cursor.spineIndex;
    var sentIdx = cursor.sentenceIndex - 1;
    while (sIdx >= 0) {
      final chapter = chapters[sIdx];
      if (sentIdx >= 0 && sentIdx < chapter.length) {
        final unit = chapter[sentIdx];
        cursor
          ..spineIndex = unit.spineIndex
          ..sentenceIndex = unit.sentenceIndex
          ..cfi = unit.cfi
          ..chapterTitle = unit.chapterTitle;
        return unit;
      }
      sIdx--;
      if (sIdx >= 0) sentIdx = chapters[sIdx].length - 1;
    }
    return null;
  }

  @override
  Future<TtsSentenceUnit?> jumpToSection(TtsCursor cursor, int delta) async {
    final target = cursor.spineIndex + delta;
    if (target < 0 || target >= chapters.length) return null;
    final unit = chapters[target].first;
    cursor
      ..spineIndex = unit.spineIndex
      ..sentenceIndex = unit.sentenceIndex
      ..cfi = unit.cfi
      ..chapterTitle = unit.chapterTitle;
    return unit;
  }

  @override
  Future<void> dispose() async {}
}

class _FakeHighlightSink implements TtsHighlightSink {
  _FakeHighlightSink({
    this.hangHighlight = false,
    this.throwHighlight = false,
  });

  final bool hangHighlight;
  final bool throwHighlight;

  final List<({TtsSentenceUnit unit, bool scrollIntoView, bool pushHistory})>
      highlights = [];
  final List<({TtsSentenceUnit unit, bool pushHistory})> locates = [];
  int clears = 0;

  @override
  Future<void> highlightBestEffort(
    TtsSentenceUnit unit, {
    bool scrollIntoView = false,
    bool pushHistory = false,
    Duration timeout = const Duration(seconds: 2),
  }) {
    highlights.add((
      unit: unit,
      scrollIntoView: scrollIntoView,
      pushHistory: pushHistory,
    ));
    if (throwHighlight) {
      return Future.error(StateError('WebView suspended'));
    }
    if (hangHighlight) {
      return Completer<void>().future;
    }
    return Future.value();
  }

  @override
  Future<void> locateAndHighlight(
    TtsSentenceUnit unit, {
    bool pushHistory = true,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    locates.add((unit: unit, pushHistory: pushHistory));
    if (throwHighlight) {
      throw StateError('WebView unavailable');
    }
  }

  @override
  Future<void> clearHighlight() async {
    clears++;
    if (throwHighlight) {
      throw StateError('clear failed');
    }
  }
}

class _FakeAudioOutput implements TtsAudioOutput {
  final _completeController = StreamController<void>.broadcast();
  final List<Uint8List> playedBytes = [];
  bool disposed = false;

  void completeCurrent() {
    if (!_completeController.isClosed) {
      _completeController.add(null);
    }
  }

  @override
  Stream<void> get onComplete => _completeController.stream;

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> playBytes(Uint8List bytes) async {
    playedBytes.add(bytes);
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    disposed = true;
    await _completeController.close();
  }
}

class _FakeWebViewController implements EpubWebViewController {
  Future<EpubJavaScriptResult> Function(String body)? onCallAsync;

  @override
  void addJavaScriptHandler({
    required String handlerName,
    required EpubJavaScriptHandler callback,
  }) {}

  @override
  Future<EpubJavaScriptResult> callAsyncJavaScript({
    required String functionBody,
  }) async {
    final handler = onCallAsync;
    if (handler != null) return handler(functionBody);
    return const EpubJavaScriptResult();
  }

  @override
  Future<dynamic> evaluate(String source) async => null;

  @override
  Future<void> execute(String source) async {}

  @override
  Future<void> setBrowserFocus(bool focus) async {}
}

TtsBookContext _sampleBook({
  String filePath = '/tmp/book.epub',
  bool persistProgress = true,
}) =>
    TtsBookContext(
      bookId: 42,
      title: 'Test Book',
      author: 'Test Author',
      coverFullPath: '',
      filePath: filePath,
      persistProgress: persistProgress,
    );

List<List<TtsSentenceUnit>> _sampleChapters() => [
      [
        TtsSentenceUnit(
          spineIndex: 0,
          chapterTitle: 'Chapter 1',
          sentenceIndex: 0,
          text: 'One A.',
          charOffset: 0,
          cfi: 'epubcfi(/6/2!/4/2/1:0)',
          contextHash: TtsSentenceUnit.computeContextHash('One A.'),
        ),
        TtsSentenceUnit(
          spineIndex: 0,
          chapterTitle: 'Chapter 1',
          sentenceIndex: 1,
          text: 'One B.',
          charOffset: 7,
          cfi: 'epubcfi(/6/2!/4/2/1:7)',
          contextHash: TtsSentenceUnit.computeContextHash('One B.'),
        ),
      ],
      [
        TtsSentenceUnit(
          spineIndex: 1,
          chapterTitle: 'Chapter 2',
          sentenceIndex: 0,
          text: 'Two A.',
          charOffset: 0,
          cfi: 'epubcfi(/6/4!/4/2/1:0)',
          contextHash: TtsSentenceUnit.computeContextHash('Two A.'),
        ),
        TtsSentenceUnit(
          spineIndex: 1,
          chapterTitle: 'Chapter 2',
          sentenceIndex: 1,
          text: 'Two B.',
          charOffset: 7,
          cfi: 'epubcfi(/6/4!/4/2/1:7)',
          contextHash: TtsSentenceUnit.computeContextHash('Two B.'),
        ),
      ],
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
  });

  group('TtsPlaybackCoordinator', () {
    test(
      'persists only on chapter change and pause/stop, updates MediaItem, and ignores hung/throwing highlight sink',
      () async {
        final persisted = <String>[];
        final mediaTitles = <String>[];
        final coordinator = TtsPlaybackCoordinator(
          onPersistProgress: (_, unit) async {
            persisted.add(unit.cfi!);
          },
          onMediaItemUpdate: (_, title) {
            mediaTitles.add(title);
          },
        );
        final source = _FakeTtsTextSource(_sampleChapters());
        final hungSink = _FakeHighlightSink(hangHighlight: true);

        await coordinator.configureSession(
          book: _sampleBook(),
          primarySource: source,
          highlightSink: hungSink,
        );

        final first = await coordinator.start();
        expect(first?.text, 'One A.');
        expect(mediaTitles, ['Chapter 1']);
        expect(persisted, isEmpty);
        expect(coordinator.isFollowing, isTrue);
        expect(hungSink.highlights.last.scrollIntoView, isTrue);
        expect(hungSink.highlights.last.pushHistory, isFalse);

        // Pausing auto-follow (e.g. manual page turn) keeps highlighting without scrolling.
        coordinator.pauseFollowing();
        expect(coordinator.isFollowing, isFalse);
        final second = await coordinator.advance();
        expect(second?.text, 'One B.');
        expect(hungSink.highlights.last.scrollIntoView, isFalse);
        expect(mediaTitles, ['Chapter 1']);
        expect(persisted, isEmpty);

        // Cross into Chapter 2: MediaItem updates and new chapter CFI persists.
        final third = await coordinator.advance();
        expect(third?.text, 'Two A.');
        expect(mediaTitles, ['Chapter 1', 'Chapter 2']);
        expect(persisted, ['epubcfi(/6/4!/4/2/1:0)']);

        // Advance within Chapter 2: no extra persist yet.
        final fourth = await coordinator.advance();
        expect(fourth?.text, 'Two B.');
        expect(persisted, ['epubcfi(/6/4!/4/2/1:0)']);

        // Pause persists current sentence; immediate stop deduplicates same CFI.
        await coordinator.onPaused();
        expect(persisted, [
          'epubcfi(/6/4!/4/2/1:0)',
          'epubcfi(/6/4!/4/2/1:7)',
        ]);
        await coordinator.onStopped();
        expect(persisted.length, 2);

        // Throwing sink also never blocks playback or locate.
        final throwingSink = _FakeHighlightSink(throwHighlight: true);
        coordinator.attachHighlightSink(throwingSink, bookId: 42);
        await coordinator.onUnitStarted(fourth!);
        expect(await coordinator.locateCurrentPosition(), isFalse);
        expect(throwingSink.locates.single.unit.text, 'Two B.');
        expect(throwingSink.locates.single.pushHistory, isTrue);
        // Locate re-enables following even if sink errored.
        expect(coordinator.isFollowing, isTrue);

        // Working sink receives explicit locate with full unit metadata.
        final okSink = _FakeHighlightSink();
        coordinator.attachHighlightSink(okSink, bookId: 42);
        coordinator.pauseFollowing();
        expect(await coordinator.syncCurrentPositionIfFollowing(), isFalse);
        expect(await coordinator.locateCurrentPosition(), isTrue);
        expect(coordinator.isFollowing, isTrue);
        expect(okSink.locates.last.unit.cfi, 'epubcfi(/6/4!/4/2/1:7)');
        expect(okSink.locates.last.unit.contextHash, fourth.contextHash);
        expect(okSink.locates.last.pushHistory, isTrue);

        // Foreground resume syncs without pushing navigation history.
        expect(await coordinator.syncCurrentPositionIfFollowing(), isTrue);
        expect(okSink.locates.last.pushHistory, isFalse);

        await coordinator.dispose();
      },
    );

    test('createTextSources uses Dart source by default, excludes PDF, and honors override', () {
      TypedReaderBridge? bridge() => null;

      final disabled = TtsPlaybackCoordinator.createTextSources(
        book: _sampleBook(filePath: '/tmp/a.epub'),
        bridgeProvider: bridge,
        useNativeEngine: false,
      );
      expect(disabled.primary, isA<WebViewTtsTextSource>());
      expect(disabled.fallback, isNull);

      final pdf = TtsPlaybackCoordinator.createTextSources(
        book: _sampleBook(filePath: '/tmp/doc.pdf'),
        bridgeProvider: bridge,
      );
      expect(pdf.primary, isA<WebViewTtsTextSource>());
      expect(pdf.fallback, isNull);

      final epub = TtsPlaybackCoordinator.createTextSources(
        book: _sampleBook(filePath: '/tmp/a.epub'),
        bridgeProvider: bridge,
      );
      expect(epub.primary, isA<DartTtsTextSource>());
      expect(epub.fallback, isA<WebViewTtsTextSource>());
    });

    test('silently falls back to WebView source on parse error at start and mid-book',
        () async {
      // Case 1: failure during initial seekToCfi.
      final c1 = TtsPlaybackCoordinator();
      final badStart = _FakeTtsTextSource(
        _sampleChapters(),
        throwOnSeek: const BookContentException('corrupt opf'),
      );
      final fallback1 = _FakeTtsTextSource(_sampleChapters(), isBackgroundSafe: false);
      await c1.configureSession(
        book: _sampleBook(),
        primarySource: badStart,
        fallbackSource: fallback1,
      );
      final unit = await c1.start();
      expect(unit?.text, 'One A.');
      expect(c1.isUsingFallback, isTrue);

      // Case 2: failure mid-book during peekNext.
      final c2 = TtsPlaybackCoordinator();
      final badMid = _FakeTtsTextSource(_sampleChapters());
      final fallback2 = _FakeTtsTextSource(_sampleChapters(), isBackgroundSafe: false);
      await c2.configureSession(
        book: _sampleBook(),
        primarySource: badMid,
        fallbackSource: fallback2,
      );
      await c2.start();
      badMid.throwOnPeek = StateError('corrupt chapter 2');

      final prefetchCursor = c2.createPrefetchCursor()!;
      final peeked = await c2.peekNextFrom(
        prefetchCursor,
        3,
        includeCurrent: true,
      );
      expect(c2.isUsingFallback, isTrue);
      expect(peeked.map((u) => u.text).toList(), ['One A.', 'One B.', 'Two A.']);

      await c1.dispose();
      await c2.dispose();
    });
  });

  group('WebViewTtsTextSource', () {
    test('translates cloned prefetch cursor into accurate ttsCollectDetails offset',
        () async {
      final offsets = <String>[];
      final fakeController = _FakeWebViewController()
        ..onCallAsync = (body) async {
          offsets.add(body);
          if (body.contains('ttsCurrentDetail')) {
            return const EpubJavaScriptResult(
              value: {'text': 'One A.', 'cfi': 'epubcfi(/6/2!/4/2/1:0)'},
            );
          }
          if (body.contains('ttsCollectDetails(2, true, 1)')) {
            return const EpubJavaScriptResult(
              value: [
                {'text': 'One A.', 'cfi': 'epubcfi(/6/2!/4/2/1:0)'},
                {'text': 'One B.', 'cfi': 'epubcfi(/6/2!/4/2/1:7)'},
              ],
            );
          }
          if (body.contains('ttsCollectDetails(1, false, 2)')) {
            return const EpubJavaScriptResult(
              value: [
                {'text': 'One C.', 'cfi': 'epubcfi(/6/2!/4/2/1:14)'},
              ],
            );
          }
          return const EpubJavaScriptResult(value: []);
        };
      final bridge = TypedReaderBridge(fakeController);
      final coordinator = TtsPlaybackCoordinator();
      final source = WebViewTtsTextSource(bridgeProvider: () => bridge);

      await coordinator.configureSession(
        book: _sampleBook(),
        primarySource: source,
      );
      await coordinator.start();
      final prefetch = coordinator.createPrefetchCursor()!;
      final firstBatch =
          await coordinator.peekNextFrom(prefetch, 2, includeCurrent: true);
      expect(firstBatch.map((u) => u.text).toList(), ['One A.', 'One B.']);
      expect(prefetch.sentenceIndex, 1);

      final secondBatch =
          await coordinator.peekNextFrom(prefetch, 1, includeCurrent: false);
      expect(secondBatch.map((u) => u.text).toList(), ['One C.']);
      expect(
        offsets.any((b) => b.contains('ttsCollectDetails(1, false, 2)')),
        isTrue,
      );

      bridge.dispose();
      await coordinator.dispose();
    });
  });

  group('OnlineTts', () {
    test(
      'prefetches across chapters without advancing playback cursor or MediaItem prematurely',
      () async {
        final persisted = <String>[];
        final mediaTitles = <String>[];
        final coordinator = TtsPlaybackCoordinator(
          onPersistProgress: (_, unit) async => persisted.add(unit.cfi!),
          onMediaItemUpdate: (_, title) => mediaTitles.add(title),
        );
        final source = _FakeTtsTextSource(_sampleChapters());
        final sink = _FakeHighlightSink(hangHighlight: true);
        await coordinator.configureSession(
          book: _sampleBook(),
          primarySource: source,
          highlightSink: sink,
        );

        final fakeAudio = _FakeAudioOutput();
        final synthesized = <String>[];
        final tts = OnlineTts.forTesting(
          audioOutputFactory: (_) async => fakeAudio,
          synthesizer: (text, _, __, ___) async {
            synthesized.add(text);
            return Uint8List.fromList([text.length]);
          },
        );
        await tts.initCoordinator(coordinator);

        final speakFuture = tts.speak();
        // Wait until all 4 sentences across BOTH chapters are prefetched AND
        // sentence 0 has actually begun playing.
        for (var i = 0;
            i < 60 && (synthesized.length < 4 || fakeAudio.playedBytes.isEmpty);
            i++) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }

        expect(synthesized, ['One A.', 'One B.', 'Two A.', 'Two B.']);
        expect(fakeAudio.playedBytes.length, 1);
        // Playback cursor is STILL on Chapter 1 sentence 0 even though Chapter 2
        // has already been prefetched!
        expect(coordinator.playbackCursor?.spineIndex, 0);
        expect(coordinator.playbackCursor?.sentenceIndex, 0);
        expect(mediaTitles, ['Chapter 1']);
        expect(persisted, isEmpty);

        // Finish Chapter 1 sentence 0 -> still Chapter 1.
        fakeAudio.completeCurrent();
        for (var i = 0; i < 40 && fakeAudio.playedBytes.length < 2; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        expect(coordinator.playbackCursor?.spineIndex, 0);
        expect(coordinator.playbackCursor?.sentenceIndex, 1);
        expect(mediaTitles, ['Chapter 1']);
        expect(persisted, isEmpty);

        // Finish Chapter 1 sentence 1 -> enters Chapter 2 -> updates MediaItem + persists!
        fakeAudio.completeCurrent();
        for (var i = 0; i < 40 && fakeAudio.playedBytes.length < 3; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        expect(coordinator.currentUnit?.text, 'Two A.');
        expect(mediaTitles, ['Chapter 1', 'Chapter 2']);
        expect(persisted, ['epubcfi(/6/4!/4/2/1:0)']);

        // Finish remaining sentences -> stops cleanly at end of book.
        fakeAudio.completeCurrent();
        for (var i = 0; i < 40 && fakeAudio.playedBytes.length < 4; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        fakeAudio.completeCurrent();
        await speakFuture.timeout(const Duration(seconds: 2));

        expect(tts.ttsStateNotifier.value, TtsStateEnum.stopped);
        expect(persisted, [
          'epubcfi(/6/4!/4/2/1:0)',
          'epubcfi(/6/4!/4/2/1:7)',
        ]);
        await coordinator.dispose();
      },
    );

    test('rate change bumps fetchVersion and discards stale in-flight audio',
        () async {
      final coordinator = TtsPlaybackCoordinator();
      await coordinator.configureSession(
        book: _sampleBook(),
        primarySource: _FakeTtsTextSource(_sampleChapters()),
      );

      final fakeAudio = _FakeAudioOutput();
      final staleCompleter = Completer<Uint8List>();
      final calls = <({String text, double rate})>[];
      final tts = OnlineTts.forTesting(
        audioOutputFactory: (_) async => fakeAudio,
        synthesizer: (text, _, rate, __) {
          calls.add((text: text, rate: rate));
          if (text == 'One B.' && rate == 1.0) {
            return staleCompleter.future;
          }
          return Future.value(Uint8List.fromList([(rate * 10).round()]));
        },
      );
      await tts.initCoordinator(coordinator);

      Prefs().ttsRate = 1.0;
      final speakFuture = tts.speak();
      // Wait for One A. to begin playing and One B. (rate 1.0) to be in-flight.
      for (var i = 0;
          i < 60 &&
              (fakeAudio.playedBytes.isEmpty ||
                  !calls.any((c) => c.text == 'One B.' && c.rate == 1.0));
          i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }

      final vBefore = tts.audioFetchVersion;
      tts.rate = 1.5;
      expect(tts.audioFetchVersion, vBefore + 1);

      // Wait for re-fetch at rate 1.5 to run and finish WITHOUT waiting for stale One B.
      for (var i = 0;
          i < 60 && !calls.any((c) => c.text == 'One B.' && c.rate == 1.5);
          i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(calls.any((c) => c.text == 'One B.' && c.rate == 1.5), isTrue);

      // Now complete the stale rate=1.0 request; its marker byte (10) must be discarded.
      staleCompleter.complete(Uint8List.fromList([10]));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Advance past One A. -> next played bytes must come from rate 1.5 (byte 15), not stale 10.
      fakeAudio.completeCurrent();
      for (var i = 0; i < 40 && fakeAudio.playedBytes.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(fakeAudio.playedBytes.length, 2);
      expect(fakeAudio.playedBytes.last, Uint8List.fromList([15]));

      await tts.stop();
      await speakFuture.timeout(const Duration(seconds: 2));
      await coordinator.dispose();
    });
  });
}
