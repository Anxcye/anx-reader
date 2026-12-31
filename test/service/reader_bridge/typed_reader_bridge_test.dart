import 'dart:async';
import 'dart:convert';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/reader_bridge/typed_reader_bridge.dart';
import 'package:anx_reader/utils/webView/epub_webview_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeEpubWebViewController implements EpubWebViewController {
  final List<String> executed = [];
  final List<String> evaluated = [];
  final List<String> asyncBodies = [];
  final List<bool> focusCalls = [];
  final Map<String, EpubJavaScriptHandler> handlers = {};

  Future<void> Function(String source)? onExecute;
  Future<dynamic> Function(String source)? onEvaluate;
  Future<EpubJavaScriptResult> Function(String functionBody)? onCallAsync;

  @override
  Future<void> execute(String source) async {
    executed.add(source);
    if (onExecute != null) await onExecute!(source);
  }

  @override
  Future<dynamic> evaluate(String source) async {
    evaluated.add(source);
    if (onEvaluate != null) {
      return onEvaluate!(source);
    }
    return null;
  }

  @override
  Future<EpubJavaScriptResult> callAsyncJavaScript({
    required String functionBody,
  }) async {
    asyncBodies.add(functionBody);
    if (onCallAsync != null) {
      return onCallAsync!(functionBody);
    }
    return const EpubJavaScriptResult(value: null);
  }

  @override
  void addJavaScriptHandler({
    required String handlerName,
    required EpubJavaScriptHandler callback,
  }) {
    handlers[handlerName] = callback;
  }

  @override
  Future<void> setBrowserFocus(bool focus) async {
    focusCalls.add(focus);
  }
}

void main() {
  group('TypedReaderBridge', () {
    late _FakeEpubWebViewController fake;
    late TypedReaderBridge bridge;

    setUp(() {
      fake = _FakeEpubWebViewController();
      bridge = TypedReaderBridge(
        fake,
        defaultTimeout: const Duration(milliseconds: 80),
      );
    });

    test('reads the original spine in order and preserves empty sections',
        () async {
      fake.onEvaluate = (_) async => 3;
      final texts = ['Scene one', '', 'Scene three'];
      fake.onCallAsync = (body) async {
        final i = fake.asyncBodies.length - 1;
        expect(body, contains('sections[$i]'));
        return EpubJavaScriptResult(value: texts[i]);
      };
      expect(await bridge.readSpine(cancelled: () => false), texts);
    });

    test('stopping a spine read does not request the next section', () async {
      fake.onEvaluate = (_) async => 5;
      fake.onCallAsync = (_) async => const EpubJavaScriptResult(value: 'One');
      await expectLater(
          bridge.readSpine(cancelled: () => fake.asyncBodies.isNotEmpty),
          throwsStateError);
      expect(fake.asyncBodies, hasLength(1));
    });

    test('selection uses an escaped CFI and requires a resolved prefix',
        () async {
      const cfi = "epubcfi(/6/4[ch'1]!/4/2:0)";
      fake.onCallAsync =
          (_) async => const EpubJavaScriptResult(value: [3, 'The train 🚂']);
      expect(
          await bridge.textPosition(cfi), (section: 3, prefix: 'The train 🚂'));
      expect(
          fake.asyncBodies.single, contains('resolveCFI(${jsonEncode(cfi)})'));
      fake.onCallAsync = (_) async => const EpubJavaScriptResult(value: null);
      await expectLater(bridge.textPosition(cfi), throwsStateError);
    });

    test('JSON-encodes tricky characters safely in navigation and search',
        () async {
      const trickyHref = "chapter'1\"/a\\b\n#frag";
      const trickyCfi = "epubcfi(/6/4[ch'1]!/4/2:0)";
      const trickyQuery = "hello 'world' \"quoted\" `tick` \\";

      await bridge.goToHref(trickyHref);
      await bridge.goToCfi(trickyCfi);
      await bridge.removeAnnotation(trickyCfi);
      await bridge.search(trickyQuery);

      expect(fake.executed[0], 'goToHref(${jsonEncode(trickyHref)})');
      expect(fake.executed[1], 'goToCfi(${jsonEncode(trickyCfi)})');
      expect(fake.executed[2], 'removeAnnotation(${jsonEncode(trickyCfi)})');
      expect(
        fake.executed[3],
        'search(${jsonEncode(trickyQuery)}, ${jsonEncode({
              'scope': 'book',
              'matchCase': false,
              'matchDiacritics': false,
              'matchWholeWords': false
            })})',
      );
    });

    test('JSON-encodes customCSS, annotations, and renderAnnotations payload',
        () async {
      await bridge.changeStyle({
        'customCSS': "p { content: '`quoted`'; }\nbody { color: \"red\"; }",
        'fontSize': 1.2,
      });
      await bridge.addAnnotation(
        id: 42,
        type: 'highlight',
        cfi: "epubcfi(/6/2[a'b]!/4/2)",
        color: '#ff0000',
        note: "line1\nline'2",
      );
      await bridge.renderAnnotations([
        {'id': 1, 'note': "it's ok"},
      ]);

      expect(
        fake.executed[0],
        'changeStyle(${jsonEncode({
              'customCSS':
                  "p { content: '`quoted`'; }\nbody { color: \"red\"; }",
              'fontSize': 1.2
            })})',
      );
      expect(
        fake.executed[1],
        'addAnnotation(${jsonEncode({
              'id': 42,
              'type': 'highlight',
              'value': "epubcfi(/6/2[a'b]!/4/2)",
              'color': '#ff0000',
              'note': "line1 line'2"
            })})',
      );
      expect(
        fake.executed[2],
        'renderAnnotations(${jsonEncode([
              {'id': 1, 'note': "it's ok"},
            ])})',
      );
    });

    test('PDF and EPUB annotation payloads preserve arbitrary quoted text',
        () async {
      final payload = [
        {
          'id': 31,
          'type': 'bookmark',
          'value': 'epubcfi(/6/4)',
          'note': 'PDF Page 2'
        },
        {
          'id': 32,
          'type': 'highlight',
          'value': "epubcfi(/6/4[a'b]!/4/2)",
          'note': "quote ' \" backslash \\ newline\n emoji 😀"
        }
      ];
      await bridge.renderAnnotations(payload);
      final command = fake.executed.single;
      final parsed = jsonDecode(
          command.substring('renderAnnotations('.length, command.length - 1));
      expect(parsed, payload);
    });

    test('native async JS error is not accepted as an empty TTS result',
        () async {
      fake.onCallAsync =
          (_) async => const EpubJavaScriptResult(error: 'native JS rejected');
      await expectLater(bridge.ttsNext(), throwsA(isA<StateError>()));
    });

    test('parses ttsCurrentDetail and ttsCollectDetails safely', () async {
      fake.onCallAsync = (body) async {
        if (body.contains('ttsCurrentDetail')) {
          return const EpubJavaScriptResult(
            value: {'text': 'Hello world.', 'cfi': 'epubcfi(/6/2!/4/2)'},
          );
        }
        return const EpubJavaScriptResult(
          value: [
            {'text': 'Sentence 1.', 'cfi': 'epubcfi(/6/2!/4/2)'},
            {'invalid': true},
            {'text': 'Sentence 2.'},
          ],
        );
      };

      final current = await bridge.ttsCurrentDetail();
      expect(current?.text, 'Hello world.');
      expect(current?.cfi, 'epubcfi(/6/2!/4/2)');

      final details = await bridge.ttsCollectDetails(
        count: 3,
        includeCurrent: true,
        offset: 1,
      );
      expect(details.length, 2);
      expect(details[0].text, 'Sentence 1.');
      expect(details[1].text, 'Sentence 2.');
      expect(details[1].cfi, isNull);
    });

    test('throws ReaderBridgeTimeoutException when async JS hangs', () async {
      fake.onCallAsync = (_) => Completer<EpubJavaScriptResult>().future;

      await expectLater(
        bridge.ttsNext(timeout: const Duration(milliseconds: 30)),
        throwsA(isA<ReaderBridgeTimeoutException>()),
      );
    });

    test(
      'execute, evaluate and async JavaScript have bounded timeouts',
      () async {
        fake.onExecute = (_) => Completer<void>().future;
        fake.onEvaluate = (_) => Completer<dynamic>().future;
        fake.onCallAsync = (_) => Completer<EpubJavaScriptResult>().future;
        await Future.wait([
          expectLater(
            bridge.goToHref('chapter'),
            throwsA(isA<ReaderBridgeTimeoutException>()),
          ),
          expectLater(
            bridge.theChapterContent(),
            throwsA(isA<ReaderBridgeTimeoutException>()),
          ),
          expectLater(
            bridge.ttsNext(),
            throwsA(isA<ReaderBridgeTimeoutException>()),
          ),
        ]);
      },
    );

    test(
      'disposing interrupts all in-flight calls and ignores late native errors',
      () async {
        final executing = Completer<void>();
        final evaluating = Completer<dynamic>();
        final calling = Completer<EpubJavaScriptResult>();
        fake.onExecute = (_) => executing.future;
        fake.onEvaluate = (_) => evaluating.future;
        fake.onCallAsync = (_) => calling.future;
        final detached = Future.wait([
          expectLater(
            bridge.goToHref('chapter'),
            throwsA(isA<ReaderBridgeDisposedException>()),
          ),
          expectLater(
            bridge.theChapterContent(),
            throwsA(isA<ReaderBridgeDisposedException>()),
          ),
          expectLater(
            bridge.ttsNext(),
            throwsA(isA<ReaderBridgeDisposedException>()),
          ),
        ]);
        bridge.dispose();
        bridge.dispose();
        await detached;
        // No stale result can mutate the new book and delayed plugin errors
        // are consumed even though the public operations have finished.
        executing.completeError(StateError('old native execution'));
        evaluating.complete('old chapter');
        calling.completeError(StateError('old native callback'));
        await Future<void>.delayed(Duration.zero);
      },
    );

    test(
      'timeout does not poison later operations or resolve from late values',
      () async {
        final delayed = Completer<EpubJavaScriptResult>();
        fake.onCallAsync = (_) => delayed.future;
        await expectLater(
          bridge.ttsNext(timeout: const Duration(milliseconds: 5)),
          throwsA(isA<ReaderBridgeTimeoutException>()),
        );
        fake.onCallAsync =
            (_) async => const EpubJavaScriptResult(value: 'new sentence');
        expect(await bridge.ttsNext(), 'new sentence');
        delayed.completeError(StateError('late timeout reply'));
        await Future<void>.delayed(Duration.zero);
        expect(await bridge.ttsPrev(), 'new sentence');
      },
    );

    test(
      'async handler already started does not return after bridge disposal',
      () async {
        final waiting = Completer<String>();
        bridge.addJavaScriptHandler(
          handlerName: 'translateText',
          callback: (_) => waiting.future,
        );
        final reply = fake.handlers['translateText']!([]);
        bridge.dispose();
        waiting.complete('old translation');
        expect(await reply, isNull);
      },
    );

    test('disposed handler also drops delayed failures', () async {
      final waiting = Completer<String>();
      bridge.addJavaScriptHandler(
          handlerName: 'translateText', callback: (_) => waiting.future);
      final reply = fake.handlers['translateText']!([]);
      bridge.dispose();
      waiting.completeError(StateError('old translation failure'));
      expect(await reply, isNull);
    });

    test('ttsHighlightBestEffort swallows timeout and errors', () async {
      fake.onCallAsync = (_) => Completer<EpubJavaScriptResult>().future;

      await expectLater(
        bridge.ttsHighlightBestEffort(
          'epubcfi(/6/2!/4/2)',
          timeout: const Duration(milliseconds: 20),
        ),
        completes,
      );
    });

    test(
      'dispose prevents further JS calls and ignores late handler callbacks',
      () async {
        var callbackCount = 0;
        bridge.addJavaScriptHandler(
          handlerName: 'onRelocated',
          callback: (_) {
            callbackCount++;
            return 'ok';
          },
        );

        expect(await fake.handlers['onRelocated']!(const []), 'ok');
        expect(callbackCount, 1);

        bridge.dispose();
        expect(bridge.isDisposed, isTrue);

        await bridge.nextPage();
        await bridge.setBrowserFocus(false);
        expect(fake.executed, isEmpty);
        expect(fake.focusCalls, isEmpty);

        expect(await fake.handlers['onRelocated']!(const []), isNull);
        expect(callbackCount, 1);

        await expectLater(
          bridge.ttsNext(),
          throwsA(isA<ReaderBridgeDisposedException>()),
        );
        expect(await bridge.isFootNoteOpen(), isFalse);
      },
    );
  });

  group('Prefs.useNativeBookEngine', () {
    test('defaults to false and persists toggle changes', () async {
      SharedPreferences.setMockInitialValues({});
      await Prefs().initPrefs();

      expect(Prefs().useNativeBookEngine, isFalse);

      Prefs().useNativeBookEngine = true;
      expect(Prefs().useNativeBookEngine, isTrue);

      Prefs().useNativeBookEngine = false;
      expect(Prefs().useNativeBookEngine, isFalse);
    });
  });
}
