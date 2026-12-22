import 'dart:convert';
import 'dart:typed_data';

import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:anx_reader/utils/get_path/get_temp_dir.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/save_image_to_path.dart';
import 'package:anx_reader/utils/save_img.dart';
import 'package:anx_reader/utils/share_file.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';

class ImageViewer extends StatefulWidget {
  final String image;
  final String bookName;

  const ImageViewer({
    super.key,
    required this.image,
    required this.bookName,
  });

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> {
  late final PhotoViewController _controller;
  bool _showChrome = true;
  Uint8List? _imageBytes;
  String? _imgType;
  MemoryImage? _imageProvider;
  int _activePointers = 0;
  int? _trackedPointer;
  Offset? _pointerDownPos;
  DateTime? _pointerDownTime;

  @override
  void initState() {
    super.initState();
    _controller = PhotoViewController();
    _decodeImage();
  }

  @override
  void didUpdateWidget(covariant ImageViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) {
      _decodeImage();
    }
  }

  void _decodeImage() {
    try {
      final List<String> parts = widget.image.split(',');
      final String base64Str = parts[1];
      final bytes = base64Decode(base64Str);
      final type = parts[0].split('/')[1].split(';')[0];
      _imageBytes = bytes;
      _imgType = type;
      _imageProvider = MemoryImage(bytes);
    } catch (e) {
      AnxLog.severe('Error decoding image: $e');
      _imageBytes = null;
      _imgType = null;
      _imageProvider = null;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleScroll(PointerScrollEvent event) {
    final double scrollDelta = event.scrollDelta.dy;
    final double currentScale = _controller.scale ?? 1.0;

    // Adjust sensitivity: negative delta = zoom in, positive = zoom out
    final double scaleFactor = scrollDelta > 0 ? 0.95 : 1.05;
    _controller.scale = (currentScale * scaleFactor).clamp(0.8, 4.0);
  }

  Widget _chromeActionButton({
    required Key key,
    required IconData icon,
    required String tooltip,
    required bool isEInk,
    required double minTap,
    required VoidCallback onPressed,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isEInk ? Colors.white : Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(isEInk ? 0 : 999),
        border: isEInk
            ? Border.all(color: Colors.black, width: 1.5)
            : null,
      ),
      child: IconButton(
        key: key,
        tooltip: tooltip,
        constraints: BoxConstraints(minWidth: minTap, minHeight: minTap),
        onPressed: onPressed,
        icon: Icon(icon, color: isEInk ? Colors.black : Colors.white),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = tokens.isEInk;
    final minTap = tokens.minTapTarget;
    final showChrome = isEInk || _showChrome;
    final imageBytes = _imageBytes;
    final imgType = _imgType;
    final imageProvider = _imageProvider;

    if (imageBytes == null || imgType == null || imageProvider == null) {
      return Material(
        color: isEInk ? Colors.white : Colors.black,
        child: Stack(
          children: [
            Center(
              child: Text(
                'Error',
                style: TextStyle(color: isEInk ? Colors.black : Colors.white),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: _chromeActionButton(
                    key: const ValueKey('image-viewer-close-btn'),
                    icon: Icons.close,
                    tooltip: '关闭',
                    isEInk: isEInk,
                    minTap: minTap,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Material(
      color: isEInk ? Colors.white : Colors.black,
      child: Listener(
        onPointerSignal: (event) {
          if (event is PointerScrollEvent) {
            _handleScroll(event);
          }
        },
        onPointerDown: (event) {
          _activePointers++;
          if (_activePointers == 1) {
            _trackedPointer = event.pointer;
            _pointerDownPos = event.position;
            _pointerDownTime = DateTime.now();
          } else {
            _trackedPointer = null;
            _pointerDownPos = null;
            _pointerDownTime = null;
          }
        },
        onPointerUp: (event) {
          final downPos = _pointerDownPos;
          final downTime = _pointerDownTime;
          final matchedSingle =
              _activePointers == 1 && _trackedPointer == event.pointer;
          _activePointers = (_activePointers - 1).clamp(0, 10);
          if (_activePointers == 0) {
            _trackedPointer = null;
            _pointerDownPos = null;
            _pointerDownTime = null;
          }
          if (!isEInk &&
              matchedSingle &&
              downPos != null &&
              downTime != null) {
            final elapsedMs =
                DateTime.now().difference(downTime).inMilliseconds;
            final delta = event.position - downPos;
            final currentScale = _controller.scale ?? 1.0;
            if (currentScale <= 1.05 &&
                elapsedMs > 0 &&
                elapsedMs < 400 &&
                delta.dy > 90 &&
                delta.dy.abs() > delta.dx.abs() * 1.5) {
              Navigator.of(context).maybePop();
            }
          }
        },
        onPointerCancel: (_) {
          _activePointers = (_activePointers - 1).clamp(0, 10);
          if (_activePointers == 0) {
            _trackedPointer = null;
            _pointerDownPos = null;
            _pointerDownTime = null;
          }
        },
        child: GestureDetector(
          onTap: isEInk
              ? null
              : () => setState(() {
                    _showChrome = !_showChrome;
                  }),
          child: Stack(
            children: [
              PhotoView(
                imageProvider: imageProvider,
                controller: _controller,
                backgroundDecoration: BoxDecoration(
                  color: isEInk ? Colors.white : Colors.black,
                ),
                loadingBuilder: (context, event) => Center(
                  child: isEInk
                      ? const Text(
                          '加载图片中…',
                          style: TextStyle(color: Colors.black),
                        )
                      : const CircularProgressIndicator(color: Colors.white),
                ),
                minScale: PhotoViewComputedScale.contained * 0.8,
                maxScale: PhotoViewComputedScale.covered * 4.0,
              ),
              if (showChrome)
                Positioned.fill(
                  key: const ValueKey('image-viewer-chrome'),
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.start,
                            children: [
                              _chromeActionButton(
                                key: const ValueKey('image-viewer-close-btn'),
                                icon: Icons.close,
                                tooltip: '关闭',
                                isEInk: isEInk,
                                minTap: minTap,
                                onPressed: () => Navigator.pop(context),
                              ),
                            ],
                          ),
                          const Spacer(),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              _chromeActionButton(
                                key: const ValueKey('image-viewer-save-btn'),
                                icon: Icons.download,
                                tooltip: '保存原图',
                                isEInk: isEInk,
                                minTap: minTap,
                                onPressed: () {
                                  SaveImg.downloadImg(
                                    imageBytes,
                                    imgType,
                                    widget.bookName,
                                  );
                                },
                              ),
                              const SizedBox(width: 10),
                              _chromeActionButton(
                                key: const ValueKey('image-viewer-share-btn'),
                                icon: Icons.share,
                                tooltip: '分享图片',
                                isEInk: isEInk,
                                minTap: minTap,
                                onPressed: () async {
                                  final path = await saveB64ImageToPath(
                                    widget.image,
                                    (await getAnxTempDir()).path,
                                    'AnxReader_${widget.bookName}',
                                  );
                                  await shareFile(filePath: path);
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
