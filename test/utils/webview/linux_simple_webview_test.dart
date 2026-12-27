import 'dart:async';

import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/utils/webView/linux_simple_webview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webview_cef/webview_cef.dart' as cef;

const _channel = MethodChannel('webview_cef');

class _NativeBrowser {
  final List<MethodCall> calls = [];
  int _id = 100;
  Object? createError;
  Completer<List<int>>? creating;
  String? failLoadUrl;

  Future<Object?> handle(MethodCall call) async {
    calls.add(call);
    switch (call.method) {
      case 'create':
        final error = createError;
        createError = null;
        if (error != null) throw error;
        if (creating != null) return creating!.future;
        return [++_id, _id];
      case 'loadUrl':
        if ((call.arguments as List)[1] == failLoadUrl) {
          throw PlatformException(code: 'load_failed');
        }
      default:
        break;
    }
    return null;
  }

  List<MethodCall> named(String name) =>
      calls.where((call) => call.method == name).toList();
}

Widget _host(Widget child) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
          body: Center(
              child: SizedBox(
        width: 300,
        height: 300,
        child: child,
      ))),
    );

Future<void> _init(WidgetTester tester, _NativeBrowser native) async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, native.handle);
  final init = cef.WebviewManager().initialize();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  await init;
}

Future<void> _pumpBrowser(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await _pumpBrowser(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await L10n.delegate.load(const Locale('en'));
  });
  testWidgets('Linux CEF latest URL, reload, close, and late native events',
      (tester) async {
    final native = _NativeBrowser()..creating = Completer<List<int>>();
    await _init(tester, native);
    final key = GlobalKey<LinuxSimpleWebViewState>();
    await tester.pumpWidget(_host(
        LinuxSimpleWebView(key: key, url: 'https://example.invalid/first')));
    await _pumpBrowser(tester);
    expect(native.named('create').single.arguments,
        'https://example.invalid/first');
    await tester.pumpWidget(_host(
        LinuxSimpleWebView(key: key, url: 'https://example.invalid/latest')));
    native.creating!.complete([101, 101]);
    await _pumpBrowser(tester);
    expect(native.named('create').length, 1);
    expect(native.named('loadUrl').map((x) => x.arguments), [
      [101, 'https://example.invalid/latest'],
    ]);
    expect(find.byType(Texture), findsOneWidget);
    await key.currentState!.reload();
    expect(native.named('reload').single.arguments, 101);
    await _unmount(tester);
    expect(native.named('close').single.arguments, 101);
    for (final event in ['onLoadStart', 'onLoadEnd']) {
      await cef.WebviewManager().methodCallhandler(MethodCall(event, {
        'browserId': 101,
        'urlId': 'https://example.invalid/latest',
      }));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing while native create is pending closes eventual browser',
      (tester) async {
    final native = _NativeBrowser()..creating = Completer<List<int>>();
    await _init(tester, native);
    await tester.pumpWidget(
        _host(const LinuxSimpleWebView(url: 'https://example.invalid/late')));
    await _pumpBrowser(tester);
    expect(native.named('create').length, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    native.creating!.complete([102, 102]);
    await _pumpBrowser(tester);
    expect(native.named('close').single.arguments, 102);
    expect(native.named('loadUrl'), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed non-PlatformException create retries fresh controller',
      (tester) async {
    final native = _NativeBrowser()..createError = MissingPluginException();
    await _init(tester, native);
    await tester.pumpWidget(
        _host(const LinuxSimpleWebView(url: 'https://example.invalid/retry')));
    await _pumpBrowser(tester);
    expect(find.text('Failed'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await _pumpBrowser(tester);
    expect(native.named('create').length, 2);
    expect(find.byType(Texture), findsOneWidget);
    await _unmount(tester);
    expect(native.named('close').length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('URL load failure is recoverable without another browser',
      (tester) async {
    final native = _NativeBrowser();
    await _init(tester, native);
    final key = GlobalKey<LinuxSimpleWebViewState>();
    await tester.pumpWidget(
        _host(LinuxSimpleWebView(key: key, url: 'https://example.invalid/a')));
    await _pumpBrowser(tester);
    native.failLoadUrl = 'https://example.invalid/b';
    await tester.pumpWidget(
        _host(LinuxSimpleWebView(key: key, url: 'https://example.invalid/b')));
    await _pumpBrowser(tester);
    expect(find.text('Failed'), findsOneWidget);
    native.failLoadUrl = null;
    await tester.tap(find.text('Retry'));
    await _pumpBrowser(tester);
    expect(native.named('create').length, 1);
    expect(native.named('loadUrl').map((c) => c.arguments).toList(), [
      [101, 'https://example.invalid/b'],
      [101, 'https://example.invalid/b'],
    ]);
    expect(find.byType(Texture), findsOneWidget);
    await _unmount(tester);
    expect(native.named('close').length, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'disposing a never-created vendor controller is safe and idempotent',
      (tester) async {
    final native = _NativeBrowser();
    await _init(tester, native);
    final controller = cef.WebviewManager().createWebView();
    await controller.dispose();
    await controller.dispose();
    expect(native.named('create'), isEmpty);
    expect(native.named('close'), isEmpty);
    await expectLater(controller.initialize('about:blank'), throwsStateError);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'closing one CEF view does not remove another browser or callbacks',
      (tester) async {
    final native = _NativeBrowser();
    await _init(tester, native);
    final first = cef.WebviewManager().createWebView();
    final second = cef.WebviewManager().createWebView();
    final a = first.initialize('https://example.invalid/a');
    final b = second.initialize('https://example.invalid/b');
    await _pumpBrowser(tester);
    await a;
    await b;
    var callbackCount = 0;
    second.setWebviewListener(cef.WebviewEventsListener(
      onLoadEnd: (_, __) => callbackCount++,
    ));
    await first.dispose();
    await cef.WebviewManager().methodCallhandler(const MethodCall('onLoadEnd', {
      'browserId': 101,
      'urlId': 'https://example.invalid/a',
    }));
    await cef.WebviewManager().methodCallhandler(const MethodCall('onLoadEnd', {
      'browserId': 102,
      'urlId': 'https://example.invalid/b',
    }));
    expect(callbackCount, 1);
    await second.reload();
    expect(native.named('reload').single.arguments, 102);
    await second.dispose();
    expect(native.named('close').map((c) => c.arguments), [101, 102]);
    expect(tester.takeException(), isNull);
  });
}
