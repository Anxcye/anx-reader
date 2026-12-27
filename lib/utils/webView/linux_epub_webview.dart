import 'dart:async';
import 'dart:convert';

import 'package:anx_reader/utils/webView/epub_webview_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_cef/webview_cef.dart' as cef;

const _flutterInAppWebViewBridgeScript = r'''
  window.flutter_inappwebview = window.flutter_inappwebview || {};
  window.flutter_inappwebview.callHandler = function(name, ...args) {
    return new Promise((resolve, reject) => {
      try {
        external.JavaScriptChannel('AnxBridge', { name, args }, (result) => {
          try {
            resolve(JSON.parse(result));
          } catch (_) {
            resolve(result);
          }
        });
      } catch (error) {
        reject(error);
      }
    });
  };
''';

class _PendingReaderCall {
  _PendingReaderCall(this.completer, this.timer);

  final Completer<EpubJavaScriptResult> completer;
  final Timer timer;
}

class LinuxEpubWebViewController
    implements EpubWebViewController, BoundedEpubAsyncController {
  LinuxEpubWebViewController(
    this._controller, {
    this.onLoadStop,
    this.onConsoleMessage,
  });

  final cef.WebViewController _controller;
  final void Function(EpubWebViewController controller, Uri? url)? onLoadStop;
  final void Function(int level, String message, String source, int line)?
      onConsoleMessage;
  final Map<String, EpubJavaScriptHandler> _handlers = {};
  final Map<String, _PendingReaderCall> _asyncCalls = {};
  int _nextAsyncCallId = 0;
  bool _listenerAttached = false;
  bool _disposed = false;

  bool get isDisposed => _disposed;

  @visibleForTesting
  int get pendingCallCount => _asyncCalls.length;

  Future<void> initialize(String url) async {
    if (_disposed) return;
    if (!_listenerAttached) {
      _controller.setWebviewListener(
        cef.WebviewEventsListener(
          onConsoleMessage: (level, message, source, line) {
            if (_disposed) return;
            onConsoleMessage?.call(level, message, source, line);
            if (kDebugMode) {
              debugPrint('CEF console[$level] $source:$line $message');
            }
          },
          onLoadEnd: (controller, loadedUrl) {
            if (_disposed) return;
            onLoadStop?.call(this, Uri.tryParse(loadedUrl));
          },
        ),
      );
      _listenerAttached = true;
    }

    await _controller.initialize('about:blank');
    if (_disposed) return;
    await _controller.setJavaScriptChannels({
      cef.JavascriptChannel(
        name: 'AnxBridge',
        onMessageReceived: _handleBridgeMessage,
      ),
      cef.JavascriptChannel(
        name: 'AnxEval',
        onMessageReceived: _handleEvalMessage,
      ),
    });
    if (_disposed) return;
    await _controller.loadUrl(url);
  }

  Widget get widget => ValueListenableBuilder<bool>(
        valueListenable: _controller,
        builder: (context, ready, child) =>
            ready ? _controller.webviewWidget : _controller.loadingWidget,
      );

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    cancelPendingReaderCalls();
    _handlers.clear();
    await _controller.dispose();
  }

  @override
  void cancelPendingReaderCalls() {
    for (final id in _asyncCalls.keys.toList()) {
      _failPending(id, StateError('Reader JS calls cancelled'));
    }
  }

  void _failPending(String id, Object error, [StackTrace? stackTrace]) {
    final call = _asyncCalls.remove(id);
    if (call == null) return;
    call.timer.cancel();
    call.completer.completeError(error, stackTrace);
  }

  @override
  Future<dynamic> evaluate(String source) {
    if (_disposed) {
      return Future.error(StateError('Reader controller disposed'));
    }
    return _controller.evaluateJavascript(source);
  }

  @override
  Future<void> execute(String source) {
    if (_disposed) {
      return Future.error(StateError('Reader controller disposed'));
    }
    return _controller.executeJavaScript(source);
  }

  @override
  Future<EpubJavaScriptResult> callAsyncJavaScript({
    required String functionBody,
  }) =>
      callAsyncJavaScriptBounded(
        functionBody: functionBody,
        timeout: const Duration(seconds: 15),
      );

  @override
  Future<EpubJavaScriptResult> callAsyncJavaScriptBounded({
    required String functionBody,
    required Duration timeout,
  }) {
    if (_disposed) {
      return Future.error(StateError('Reader controller disposed'));
    }
    final id = (_nextAsyncCallId++).toString();
    final completer = Completer<EpubJavaScriptResult>();
    final timer = Timer(timeout, () {
      _failPending(
        id,
        TimeoutException('Reader JS callback timed out', timeout),
      );
    });
    _asyncCalls[id] = _PendingReaderCall(completer, timer);

    final script = '''
      (() => {
        Promise.resolve((async () => {
          $functionBody
        })()).then((value) => {
          AnxEval({ id: '$id', value });
        }).catch((error) => {
          AnxEval({ id: '$id', error: String(error) });
        });
      })();
    ''';

    // Observe native execution immediately, but do not wait for it before
    // returning the pending result: disposal/timeouts can otherwise strand
    // the returned Future or complete a not-yet-observed error.
    unawaited(
      Future<void>.sync(() => _controller.executeJavaScript(script)).then<void>(
        (_) {},
        onError: (Object error, StackTrace stackTrace) {
          _failPending(id, error, stackTrace);
        },
      ),
    );
    return completer.future;
  }

  @override
  void addJavaScriptHandler({
    required String handlerName,
    required EpubJavaScriptHandler callback,
  }) {
    if (!_disposed) _handlers[handlerName] = callback;
  }

  @override
  Future<void> setBrowserFocus(bool focus) {
    if (_disposed) return Future<void>.value();
    return _controller.setClientFocus(focus);
  }

  Future<void> _handleBridgeMessage(cef.JavascriptMessage message) async {
    if (_disposed) return;
    try {
      final decoded = jsonDecode(message.message);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Malformed reader bridge message');
      }
      final name = decoded['name'] as String?;
      final args = (decoded['args'] as List<dynamic>?) ?? const [];
      final handler = name == null ? null : _handlers[name];
      final result = handler == null ? null : await handler(args);
      if (_disposed) return;
      await _replyToBridge(message, false, jsonEncode(result));
    } catch (error) {
      if (_disposed) return;
      await _replyToBridge(message, true, jsonEncode('Reader bridge failed'));
    }
  }

  Future<void> _replyToBridge(
      cef.JavascriptMessage message, bool error, String result) async {
    if (_disposed) return;
    try {
      await _controller.sendJavaScriptChannelCallBack(
          error, result, message.callbackId, message.frameId);
    } catch (_) {
      // The native frame can close before a pending response is sent.
    }
  }

  void _handleEvalMessage(cef.JavascriptMessage message) {
    if (_disposed) return;
    final Map<String, dynamic> payload;
    try {
      final decoded = jsonDecode(message.message);
      if (decoded is! Map<String, dynamic>) return;
      payload = decoded;
    } catch (error) {
      if (kDebugMode) {
        debugPrint('CEF AnxEval malformed payload: ${error.runtimeType}');
      }
      return;
    }

    final id = payload['id']?.toString();
    if (id == null) return;

    final call = _asyncCalls.remove(id);
    if (call == null) return;
    call.timer.cancel();

    if (payload.containsKey('error')) {
      call.completer.completeError(StateError(payload['error'].toString()));
    } else {
      call.completer.complete(EpubJavaScriptResult(value: payload['value']));
    }
  }
}

class LinuxEpubWebView extends StatefulWidget {
  const LinuxEpubWebView({
    super.key,
    required this.url,
    required this.onWebViewCreated,
    this.onLoadStop,
  });

  final String url;
  final FutureOr<void> Function(EpubWebViewController controller)
      onWebViewCreated;
  final void Function(EpubWebViewController controller, Uri? url)? onLoadStop;

  @override
  State<LinuxEpubWebView> createState() => _LinuxEpubWebViewState();
}

class _LinuxEpubWebViewState extends State<LinuxEpubWebView> {
  late final LinuxEpubWebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = LinuxEpubWebViewController(
      cef.WebviewManager().createWebView(
        loading: const Center(child: CircularProgressIndicator()),
        injectUserScripts: cef.InjectUserScripts()
          ..add(
            cef.UserScript(
              _flutterInAppWebViewBridgeScript,
              cef.ScriptInjectTime.LOAD_START,
            ),
          ),
      ),
      onLoadStop: widget.onLoadStop,
    );
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    try {
      await widget.onWebViewCreated(_controller);
      if (!mounted) return;
      await _controller.initialize(widget.url);
    } catch (error) {
      if (kDebugMode && mounted) {
        debugPrint('Reader WebView initialization failed: $error');
      }
    }
  }

  @override
  void dispose() {
    unawaited(
      _controller.dispose().catchError((Object error) {
        if (kDebugMode) debugPrint('Reader WebView dispose failed: $error');
      }),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _controller.widget;
  }
}
