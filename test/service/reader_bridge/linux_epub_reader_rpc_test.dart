import 'dart:async';
import 'dart:convert';

import 'package:anx_reader/service/reader_bridge/typed_reader_bridge.dart';
import 'package:anx_reader/utils/webView/linux_epub_webview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webview_cef/webview_cef.dart' as cef;

class FakeCefController extends Fake implements cef.WebViewController {
  final channels = <String, cef.JavascriptChannel>{};
  final scripts = <String>[];
  final urls = <String>[];
  final replies = <String>[];
  Future<void> Function(String)? execution;
  Future<void> Function()? initialization;
  int disposals = 0;

  @override
  void setWebviewListener(cef.WebviewEventsListener listener) {}

  @override
  Future<void> initialize(String url) async {
    if (initialization != null) await initialization!();
  }

  @override
  Future<void> setJavaScriptChannels(
    Set<cef.JavascriptChannel> javascriptChannels,
  ) async {
    channels.addEntries(javascriptChannels.map((c) => MapEntry(c.name, c)));
  }

  @override
  Future<void> loadUrl(String url) async {
    urls.add(url);
  }

  @override
  Future<void> executeJavaScript(String code) async {
    scripts.add(code);
    if (execution != null) await execution!(code);
  }

  @override
  Future<void> sendJavaScriptChannelCallBack(
    bool error,
    String result,
    String callbackId,
    String frameId,
  ) async {
    replies.add('$error:$result');
  }

  @override
  Future<void> dispose() async {
    disposals++;
  }

  void emit(String channel, Object payload) {
    channels[channel]!.onMessageReceived(
      cef.JavascriptMessage(jsonEncode(payload), 'callback', 'frame'),
    );
  }

  String idOf(int index) =>
      RegExp(r"id: '([0-9]+)'").firstMatch(scripts[index])!.group(1)!;
}

void main() {
  late FakeCefController native;
  late LinuxEpubWebViewController controller;
  late TypedReaderBridge bridge;

  setUp(() async {
    native = FakeCefController();
    controller = LinuxEpubWebViewController(native);
    await controller.initialize('book');
    bridge = TypedReaderBridge(controller);
  });

  tearDown(() async {
    bridge.dispose();
    await controller.dispose();
  });

  test('out-of-order replies settle only the matching CEF request', () async {
    final first = bridge.ttsNext();
    final second = bridge.ttsPrev();
    expect(controller.pendingCallCount, 2);
    native.emit('AnxEval', {'id': native.idOf(1), 'value': 'second'});
    native.emit('AnxEval', {'id': native.idOf(0), 'value': 'first'});
    expect(await second, 'second');
    expect(await first, 'first');
    expect(controller.pendingCallCount, 0);
  });

  test(
    'timeout cleans CEF request even when execute itself never completes',
    () async {
      final execute = Completer<void>();
      native.execution = (_) => execute.future;
      final future = bridge.ttsNext(timeout: const Duration(milliseconds: 5));
      await expectLater(future, throwsA(isA<ReaderBridgeTimeoutException>()));
      expect(controller.pendingCallCount, 0);
      native.emit('AnxEval', {'id': native.idOf(0), 'value': 'stale'});
      execute.completeError(StateError('late native failure'));
      await Future<void>.delayed(Duration.zero);
      native.execution = null;
      final retry = bridge.ttsNext();
      native.emit('AnxEval', {'id': native.idOf(1), 'value': 'fresh'});
      expect(await retry, 'fresh');
      expect(controller.pendingCallCount, 0);
    },
  );

  test(
    'rejects malformed or duplicate callback IDs, surfaces JavaScript errors',
    () async {
      final future = bridge.ttsNext();
      native.channels['AnxEval']!.onMessageReceived(
        const cef.JavascriptMessage('not-json', 'callback', 'frame'),
      );
      native.emit('AnxEval', ['invalid']);
      native.emit('AnxEval', {'id': 'unrelated', 'value': 'wrong book'});
      expect(controller.pendingCallCount, 1);
      final expectation = expectLater(future, throwsA(isA<StateError>()));
      native.emit('AnxEval', {'id': native.idOf(0), 'error': 'failed'});
      native.emit('AnxEval', {
        'id': native.idOf(0),
        'value': 'stale duplicate',
      });
      await expectation;
      expect(controller.pendingCallCount, 0);
    },
  );

  test(
    'dispose fails in-flight requests even before native execute resolves',
    () async {
      final execute = Completer<void>();
      native.execution = (_) => execute.future;
      final future = bridge.ttsNext();
      final expectation = expectLater(
        future,
        throwsA(isA<ReaderBridgeDisposedException>()),
      );
      bridge.dispose();
      await expectation;
      expect(controller.pendingCallCount, 0);
      await controller.dispose();
      await controller.dispose();
      expect(native.disposals, 1);
      native.emit('AnxEval', {'id': native.idOf(0), 'value': 'stale'});
      execute.completeError(StateError('late native failure'));
      await Future<void>.delayed(Duration.zero);
    },
  );

  test(
    'initialization cannot register channels or load a book after dispose',
    () async {
      final pending = Completer<void>();
      final ce = FakeCefController()..initialization = () => pending.future;
      final old = LinuxEpubWebViewController(ce);
      final init = old.initialize('book');
      await old.dispose();
      pending.complete();
      await init;
      expect(ce.channels, isEmpty);
      expect(ce.urls, isEmpty);
    },
  );

  test(
    'async handler emits no bridge response after controller disposal',
    () async {
      final reply = Completer<String>();
      controller.addJavaScriptHandler(
        handlerName: 'translateText',
        callback: (_) => reply.future,
      );
      native.emit('AnxBridge', {
        'name': 'translateText',
        'args': ['text'],
      });
      await controller.dispose();
      reply.complete('stale answer');
      await Future<void>.delayed(Duration.zero);
      expect(native.replies, isEmpty);
    },
  );
}
