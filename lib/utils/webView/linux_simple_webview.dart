import 'dart:async';

import 'package:anx_reader/utils/log/common.dart';
import 'package:flutter/material.dart';
import 'package:webview_cef/webview_cef.dart' as cef;

/// Reusable lightweight CEF WebView widget for Linux (where
/// `flutter_inappwebview` has no platform implementation).
class LinuxSimpleWebView extends StatefulWidget {
  const LinuxSimpleWebView({
    super.key,
    required this.url,
    this.onCreated,
  });

  final String url;
  final void Function(cef.WebViewController controller)? onCreated;

  @override
  State<LinuxSimpleWebView> createState() => _LinuxSimpleWebViewState();
}

class _LinuxSimpleWebViewState extends State<LinuxSimpleWebView> {
  late final cef.WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = cef.WebviewManager().createWebView(
      loading: const Center(child: CircularProgressIndicator()),
      injectUserScripts: cef.InjectUserScripts(),
    );
    widget.onCreated?.call(_controller);
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      await _controller.initialize(widget.url);
    } catch (e) {
      AnxLog.warning('LinuxSimpleWebView init failed: $e');
    }
  }

  Future<void> _loadUrl(String url) async {
    try {
      await _controller.ready;
      if (mounted && _controller.value) {
        await _controller.loadUrl(url);
      }
    } catch (e) {
      AnxLog.warning('LinuxSimpleWebView loadUrl failed: $e');
    }
  }

  Future<void> _disposeSafely() async {
    try {
      await _controller.dispose();
    } catch (e) {
      AnxLog.warning('LinuxSimpleWebView dispose failed: $e');
    }
  }

  @override
  void didUpdateWidget(covariant LinuxSimpleWebView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      unawaited(_loadUrl(widget.url));
    }
  }

  @override
  void dispose() {
    unawaited(_disposeSafely());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: ValueListenableBuilder<bool>(
        valueListenable: _controller,
        builder: (context, ready, child) =>
            ready ? _controller.webviewWidget : _controller.loadingWidget,
      ),
    );
  }
}
