import 'dart:async';

import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/common/anx_button.dart';
import 'package:flutter/material.dart';
import 'package:webview_cef/webview_cef.dart' as cef;

/// Lightweight CEF browser for Linux translation and context search.
/// Keep creation, navigation and disposal ordered. Unlike the EPUB browser,
/// this browser has no JavaScript bridge or book state.
class LinuxSimpleWebView extends StatefulWidget {
  const LinuxSimpleWebView({super.key, required this.url});

  final String url;

  @override
  State<LinuxSimpleWebView> createState() => LinuxSimpleWebViewState();
}

class LinuxSimpleWebViewState extends State<LinuxSimpleWebView> {
  cef.WebViewController? _controller;
  Future<void> _work = Future<void>.value();
  bool _ready = false;
  bool _failed = false;
  bool _disposed = false;
  String? _loadedUrl;

  @override
  void initState() {
    super.initState();
    _scheduleLoad();
  }

  void _scheduleLoad() {
    _work = _work.then((_) => _loadLatest());
  }

  Future<void> _loadLatest({bool reload = false}) async {
    if (_disposed) return;
    try {
      if (!_ready) {
        final old = _controller;
        if (old != null) await _disposeSafely(old);
        if (_disposed) return;
        final controller = _controller = cef.WebviewManager().createWebView(
          injectUserScripts: cef.InjectUserScripts(),
        );
        final url = widget.url;
        await controller.initialize(url);
        if (_disposed) return;
        _ready = true;
        _loadedUrl = url;
      }
      // Changes during initialization/navigation are coalesced, and queued
      // operations always use the latest URL rather than a stale captured one.
      if (_disposed) return;
      final latest = widget.url;
      if (_loadedUrl != latest) {
        await _controller!.loadUrl(latest);
        _loadedUrl = latest;
      } else if (reload) {
        await _controller!.reload();
      }
      if (!_disposed && mounted) setState(() => _failed = false);
    } catch (error) {
      // Do not print URL, selected text or raw provider errors to application logs.
      AnxLog.warning(
        'LinuxSimpleWebView operation failed: ${error.runtimeType}',
      );
      if (!_disposed && mounted) setState(() => _failed = true);
    }
  }

  Future<void> reload() {
    if (_disposed) return Future<void>.value();
    if (_failed) setState(() => _failed = false);
    return _work = _work.then((_) => _loadLatest(reload: true));
  }

  Future<void> _disposeSafely(cef.WebViewController controller) async {
    try {
      await controller.dispose();
    } catch (error) {
      AnxLog.warning('LinuxSimpleWebView close failed: ${error.runtimeType}');
    }
  }

  @override
  void didUpdateWidget(covariant LinuxSimpleWebView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _scheduleLoad();
  }

  @override
  void dispose() {
    _disposed = true;
    // Wait for in-flight native calls before closing the existing browser.
    // The disposed flag prevents queued operations from starting a new one.
    unawaited(
      _work.then((_) async {
        final controller = _controller;
        if (controller != null) await _disposeSafely(controller);
      }),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      final l10n = L10n.of(context);
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.commonFailed),
            AnxButton.text(onPressed: reload, child: Text(l10n.commonRetry)),
          ],
        ),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: _ready
          ? _controller!.webviewWidget
          : const Padding(
              padding: EdgeInsets.all(12),
              child: ReaderSkeleton(lines: 5),
            ),
    );
  }
}
