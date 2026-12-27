import 'dart:io';
import 'dart:math' as math;

import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/utils/get_path/get_temp_dir.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/utils/save_img.dart';
import 'package:anx_reader/utils/share_file.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:anx_reader_ui/widgets/theme.dart' show type;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A reader-owned modal surface, not a navigation route. The reader manages
/// closing the layer and restoring focus; this widget owns image interaction.
class ImageViewer extends StatefulWidget {
  final String image;
  final String bookName;
  final VoidCallback onClose;

  /// Allows the desktop and touch interfaces to be exercised independently.
  /// Production uses [AnxPlatform.isDesktop].
  final bool? isDesktop;

  const ImageViewer({
    super.key,
    required this.image,
    required this.bookName,
    required this.onClose,
    this.isDesktop,
  });

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> {
  static const _minZoom = .5;
  static const _maxZoom = 8.0;

  MemoryImage? _image;
  String _extension = 'img';
  ImageStream? _stream;
  ImageStreamListener? _listener;
  Size? _natural;
  bool _failed = false;
  bool _busy = false;

  double _zoom = 1;
  double _rotation = 0;
  Offset _pan = Offset.zero;
  Size _viewport = Size.zero;

  Offset _gestureImagePoint = Offset.zero;
  double _gestureZoom = 1;
  double _gestureRotation = 0;
  double _gestureScaleInput = 1;
  double _gestureRotationInput = 0;
  int _gesturePointerCount = 0;
  Offset? _doubleTap;

  bool get _desktop => widget.isDesktop ?? AnxPlatform.isDesktop;

  @override
  void initState() {
    super.initState();
    _decodeDataUri();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveImage();
  }

  @override
  void didUpdateWidget(covariant ImageViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image == widget.image) return;
    _releaseImage();
    _natural = null;
    _failed = false;
    _zoom = 1;
    _rotation = 0;
    _pan = Offset.zero;
    _decodeDataUri();
    _resolveImage();
  }

  void _decodeDataUri() {
    _image = null;
    try {
      // The reader supplies a data URI, normally from FileReader. Keep its
      // bytes intact for animations, downloading and sharing.
      final data = UriData.parse(widget.image);
      final bytes = data.contentAsBytes();
      if (bytes.isEmpty) throw const FormatException('Empty image');
      _image = MemoryImage(bytes);
      _extension = _fileExtension(data.mimeType, bytes);
    } catch (_) {
      _failed = true;
      AnxLog.warning('Could not decode reader image data');
    }
  }

  static String _fileExtension(String mimeType, Uint8List bytes) {
    bool starts(List<int> magic, [int offset = 0]) =>
        bytes.length >= offset + magic.length &&
        List.generate(magic.length, (i) => bytes[offset + i] == magic[i])
            .every((same) => same);
    if (starts([137, 80, 78, 71, 13, 10, 26, 10])) return 'png';
    if (starts([255, 216, 255])) return 'jpeg';
    if (starts([71, 73, 70, 56])) return 'gif';
    if (starts([82, 73, 70, 70]) && starts([87, 69, 66, 80], 8)) return 'webp';
    if (starts([66, 77])) return 'bmp';
    final type = mimeType.toLowerCase();
    if (type.startsWith('image/')) {
      final subtype = type.substring(6);
      switch (subtype) {
        case 'svg+xml':
          return 'svg';
        case 'x-icon':
        case 'vnd.microsoft.icon':
          return 'ico';
        case 'x-ms-bmp':
          return 'bmp';
        case 'x-tiff':
          return 'tiff';
      }
      if (RegExp(r'^[a-z0-9][a-z0-9-]{0,23}$').hasMatch(subtype)) {
        return subtype;
      }
    }
    return 'img';
  }

  void _resolveImage() {
    final provider = _image;
    if (provider == null || _failed || _natural != null || _stream != null) {
      return;
    }
    final stream = provider.resolve(createLocalImageConfiguration(context));
    late ImageStreamListener listener;
    listener = ImageStreamListener((info, synchronous) {
      final size =
          Size(info.image.width.toDouble(), info.image.height.toDouble());
      info.dispose();
      if (!mounted || !identical(_image, provider)) return;
      stream.removeListener(listener);
      _stream = null;
      _listener = null;
      if (synchronous) {
        _natural = size;
      } else {
        setState(() => _natural = size);
      }
    }, onError: (_, __) {
      if (!mounted || !identical(_image, provider)) return;
      stream.removeListener(listener);
      _stream = null;
      _listener = null;
      // ImageStream can report cached failures synchronously in build.
      // Defer the UI notification safely even in that case.
      _failed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && identical(_image, provider)) setState(() {});
      });
      // In static/ink mode there may be no loading animation to request a
      // next frame when an asynchronous decoder error arrives.
      WidgetsBinding.instance.ensureVisualUpdate();
    });
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  void _stopListening() {
    final stream = _stream;
    final listener = _listener;
    if (stream != null && listener != null) stream.removeListener(listener);
    _stream = null;
    _listener = null;
  }

  void _releaseImage() {
    _stopListening();
    final provider = _image;
    if (provider != null) {
      // MemoryImage owns bytes specific to this viewer. Avoid retaining each
      // viewed illustration in the global cache after closing, without
      // disturbing unrelated covers or reader images.
      PaintingBinding.instance.imageCache.evict(provider);
    }
    _image = null;
  }

  @override
  void dispose() {
    _releaseImage();
    super.dispose();
  }

  static Offset _rotate(Offset point, double angle) => Offset(
        point.dx * math.cos(angle) - point.dy * math.sin(angle),
        point.dx * math.sin(angle) + point.dy * math.cos(angle),
      );

  static double _normalize(double angle) =>
      (angle + math.pi) % (2 * math.pi) - math.pi;

  static Size _rotatedBounds(Size size, double angle) {
    final c = math.cos(angle).abs();
    final s = math.sin(angle).abs();
    return Size(
        size.width * c + size.height * s, size.width * s + size.height * c);
  }

  Size _fittedSize(Size viewport, double angle) {
    final natural = _natural!;
    final bounds = _rotatedBounds(natural, angle);
    final fit = math.min(
        viewport.width / bounds.width, viewport.height / bounds.height);
    return natural * fit;
  }

  Offset _clampPan(Offset pan, Size viewport, double angle, double zoom) {
    if (_natural == null || viewport.isEmpty) return Offset.zero;
    final bounds = _rotatedBounds(_fittedSize(viewport, angle), angle) * zoom;
    final x = math.max(0.0, (bounds.width - viewport.width) / 2);
    final y = math.max(0.0, (bounds.height - viewport.height) / 2);
    return Offset(pan.dx.clamp(-x, x), pan.dy.clamp(-y, y));
  }

  /// The transformed image coordinate under the touch/scroll focal point.
  /// Represent it in normalized original image dimensions, so even a
  /// rotation that changes the contained base scale keeps the same anchor.
  Offset _imagePointAt(Offset focal) {
    final base = _fittedSize(_viewport, _rotation);
    final pan = _clampPan(_pan, _viewport, _rotation, _zoom);
    final local =
        _rotate(focal - _viewport.center(Offset.zero) - pan, -_rotation);
    return Offset(
        local.dx / (base.width * _zoom), local.dy / (base.height * _zoom));
  }

  bool _insideImage(Offset focal) {
    if (_natural == null || _failed || _viewport.isEmpty) return false;
    final local = _imagePointAt(focal);
    return local.dx.abs() <= .5 && local.dy.abs() <= .5;
  }

  void _setTransform({
    required double zoom,
    required double angle,
    required Offset focal,
    required Offset anchor,
  }) {
    if (_natural == null ||
        _viewport.isEmpty ||
        !zoom.isFinite ||
        !angle.isFinite) {
      return;
    }
    final nextAngle = _normalize(angle);
    final nextZoom = zoom.clamp(_minZoom, _maxZoom);
    final base = _fittedSize(_viewport, nextAngle);
    final offset = _rotate(
        Offset(anchor.dx * base.width, anchor.dy * base.height) * nextZoom,
        nextAngle);
    setState(() {
      _rotation = nextAngle;
      _zoom = nextZoom;
      _pan = _clampPan(focal - _viewport.center(Offset.zero) - offset,
          _viewport, nextAngle, nextZoom);
    });
  }

  void _zoomAt(double zoom, Offset focal) {
    if (_natural == null || _viewport.isEmpty) return;
    _setTransform(
      zoom: zoom,
      angle: _rotation,
      focal: focal,
      anchor: _imagePointAt(focal),
    );
  }

  void _rotateQuarter(double direction) {
    if (_natural == null || _viewport.isEmpty) return;
    final center = _viewport.center(Offset.zero);
    _setTransform(
      zoom: _zoom,
      angle: _rotation + direction * math.pi / 2,
      focal: center,
      anchor: _imagePointAt(center),
    );
  }

  void _fit() => setState(() {
        _zoom = 1;
        _pan = Offset.zero;
      });

  void _reset() => setState(() {
        _zoom = 1;
        _rotation = 0;
        _pan = Offset.zero;
      });

  void _captureGesture(Offset focal, int count,
      {double scale = 1, double angle = 0}) {
    _gestureImagePoint = _imagePointAt(focal);
    _gestureZoom = _zoom;
    _gestureRotation = _rotation;
    _gesturePointerCount = count;
    _gestureScaleInput = scale > 0 ? scale : 1;
    _gestureRotationInput = angle;
  }

  void _onScaleStart(ScaleStartDetails details) {
    if (_natural == null || _viewport.isEmpty) return;
    _captureGesture(details.localFocalPoint, details.pointerCount);
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_natural == null || _viewport.isEmpty) return;
    // Re-anchor when fingers join/leave; otherwise a new focal midpoint
    // jumps the picture or restores an earlier angle.
    if (details.pointerCount != _gesturePointerCount) {
      _captureGesture(details.localFocalPoint, details.pointerCount,
          scale: details.scale, angle: details.rotation);
      return;
    }
    final angle = details.pointerCount > 1
        ? _gestureRotation + details.rotation - _gestureRotationInput
        : _gestureRotation;
    _setTransform(
      zoom: _gestureZoom * (details.scale / _gestureScaleInput),
      angle: angle,
      focal: details.localFocalPoint,
      anchor: _gestureImagePoint,
    );
  }

  void _onScroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        event.scrollDelta.dy == 0 ||
        _natural == null) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final factor = math.exp((-event.scrollDelta.dy / 500).clamp(-1.0, 1.0));
      _zoomAt(_zoom * factor, event.localPosition);
    });
  }

  String get _safeBookName {
    final name = widget.bookName
        .replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1f]'), '_')
        .trim();
    final clipped = String.fromCharCodes(name.runes.take(80));
    return clipped.isEmpty ? 'Image' : clipped;
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy || _image == null) return;
    final error = L10n.of(context).commonFailed;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      AnxLog.warning('Image viewer save or share failed');
      if (mounted) AnxToast.show(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download() {
    final bytes = _image!.bytes;
    final name = _safeBookName;
    final extension = _extension;
    return _perform(() async {
      await SaveImg.downloadImg(bytes, extension, name);
    });
  }

  Future<void> _share() {
    final bytes = _image!.bytes;
    final name = _safeBookName;
    final extension = _extension;
    return _perform(() async {
      final temp = await (await getAnxTempDir()).createTemp('anx-image-share-');
      final file = File(
          '${temp.path}${Platform.pathSeparator}AnxReader_$name.$extension');
      await file.writeAsBytes(bytes, flush: true);
      // Keep the file in the system cache for the receiving application's
      // share lifecycle (some native share sheets read it after returning).
      await shareFile(filePath: file.path);
    });
  }

  Widget _control(
    BuildContext context,
    String label,
    ui.AnxGlyph glyph,
    VoidCallback? onTap, {
    required String id,
    bool mirror = false,
  }) {
    final s = ui.AnxTheme.of(context);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: ui.AnxPress(
        key: ValueKey('image-viewer-$id'),
        label: label,
        onTap: onTap,
        radius: 12,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: Transform.scale(
              scaleX: mirror ? -1 : 1,
              child: ui.AnxLineIcon(
                glyph,
                size: 23,
                color:
                    onTap != null ? s.text : s.secondary.withValues(alpha: .45),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _group(BuildContext context, Widget child) {
    final s = ui.AnxTheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: s.panel.withValues(
            alpha: s.ink
                ? 1
                : s.liquid
                    ? .92
                    : 1),
        borderRadius: s.corners(18),
        border: Border.all(color: s.ink ? s.text : s.line),
      ),
      child: child,
    );
  }

  Widget _header(BuildContext context) {
    final l10n = L10n.of(context);
    final ready = _natural != null && !_failed && !_busy;
    final s = ui.AnxTheme.of(context);
    return Row(
      children: [
        _group(
            context,
            _control(
                context,
                MaterialLocalizations.of(context).closeButtonTooltip,
                ui.AnxGlyph.close,
                widget.onClose,
                id: 'close')),
        const SizedBox(width: 8),
        Expanded(
          child: Center(
            child: _group(
                context,
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  child: Text(
                    widget.bookName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type(14, color: s.text),
                  ),
                )),
          ),
        ),
        const SizedBox(width: 8),
        _group(
            context,
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _control(context, l10n.commonDownload, ui.AnxGlyph.download,
                    ready ? _download : null,
                    id: 'download'),
                _control(context, l10n.shareFile, ui.AnxGlyph.share,
                    ready ? _share : null,
                    id: 'share'),
              ],
            )),
      ],
    );
  }

  Widget _footer(BuildContext context) {
    final l10n = L10n.of(context);
    final s = ui.AnxTheme.of(context);
    final ready = _natural != null && !_failed;
    final controls = _desktop
        ? <Widget>[
            _control(
                context,
                l10n.imageViewerZoomOut,
                ui.AnxGlyph.remove,
                ready && _zoom > _minZoom
                    ? () => _zoomAt(_zoom / 1.25, _viewport.center(Offset.zero))
                    : null,
                id: 'zoom-out'),
            SizedBox(
              width: 54,
              child: Center(
                  child: Text('${(_zoom * 100).round()}%',
                      key: const ValueKey('image-viewer-zoom-label'),
                      style: type(13, color: s.text))),
            ),
            _control(
                context,
                l10n.imageViewerZoomIn,
                ui.AnxGlyph.add,
                ready && _zoom < _maxZoom
                    ? () => _zoomAt(_zoom * 1.25, _viewport.center(Offset.zero))
                    : null,
                id: 'zoom-in'),
            _control(context, l10n.imageViewerRotateLeft, ui.AnxGlyph.refresh,
                ready ? () => _rotateQuarter(-1) : null,
                id: 'rotate-left'),
            _control(context, l10n.imageViewerRotateRight, ui.AnxGlyph.refresh,
                ready ? () => _rotateQuarter(1) : null,
                id: 'rotate-right', mirror: true),
            _control(context, l10n.imageViewerFit, ui.AnxGlyph.target,
                ready ? _fit : null,
                id: 'fit'),
            _control(context, l10n.commonReset, ui.AnxGlyph.restore,
                ready ? _reset : null,
                id: 'reset'),
          ]
        : <Widget>[
            Flexible(
                child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 12, end: 5),
              child: Text(l10n.imageViewerGestures,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: type(12, color: s.secondary)),
            )),
            _control(context, l10n.commonReset, ui.AnxGlyph.restore,
                ready ? _reset : null,
                id: 'reset'),
          ];
    return Center(
      child: _group(
        context,
        _desktop
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(mainAxisSize: MainAxisSize.min, children: controls),
              )
            : Row(mainAxisSize: MainAxisSize.min, children: controls),
      ),
    );
  }

  Widget _imageViewport(BuildContext context) {
    final s = ui.AnxTheme.of(context);
    final l10n = L10n.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      final size = constraints.biggest;
      _viewport = size;
      Widget content;
      if (_failed) {
        content = Center(
            child: _group(
                context,
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l10n.imageViewerError,
                      textAlign: TextAlign.center,
                      style: type(14, color: s.text)),
                )));
      } else if (_natural == null || size.isEmpty) {
        content = Center(
            child: _group(
                context,
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: !s.motion
                      ? Text(l10n.componentLoading,
                          style: type(14, color: s.text))
                      : const SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 2)),
                )));
      } else {
        final fitted = _fittedSize(size, _rotation);
        final pan = _clampPan(_pan, size, _rotation, _zoom);
        final center = size.center(Offset.zero) + pan;
        content = Stack(
          clipBehavior: Clip.hardEdge,
          fit: StackFit.expand,
          children: [
            Positioned(
              left: center.dx - fitted.width / 2,
              top: center.dy - fitted.height / 2,
              width: fitted.width,
              height: fitted.height,
              child: Transform(
                key: const ValueKey('image-viewer-transform'),
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..rotateZ(_rotation)
                  ..scaleByDouble(_zoom, _zoom, 1, 1),
                child: Image(
                  key: const ValueKey('image-viewer-picture'),
                  image: _image!,
                  width: fitted.width,
                  height: fitted.height,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                  semanticLabel: l10n.imageViewerTitle,
                  errorBuilder: (_, __, ___) => Center(
                    child: Text(l10n.imageViewerError,
                        style: type(14, color: s.text)),
                  ),
                ),
              ),
            ),
          ],
        );
      }
      return Listener(
        key: const ValueKey('image-viewer-viewport'),
        behavior: HitTestBehavior.opaque,
        onPointerSignal: _onScroll,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            if (!_insideImage(details.localPosition)) widget.onClose();
          },
          onDoubleTapDown:
              _desktop ? null : (details) => _doubleTap = details.localPosition,
          onDoubleTap: _desktop
              ? null
              : () {
                  final focal = _doubleTap;
                  if (focal == null || !_insideImage(focal)) return;
                  if (_zoom > 1.05 || _rotation.abs() > .01) {
                    _reset();
                  } else {
                    _zoomAt(2, focal);
                  }
                },
          onScaleStart: _onScaleStart,
          onScaleUpdate: _onScaleUpdate,
          child: ClipRect(child: content),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => ReaderComponentTheme.ensure(
        context,
        Builder(builder: (context) {
          final s = ui.AnxTheme.of(context);
          final body = Material(
            type: MaterialType.transparency,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  onTap: widget.onClose,
                  behavior: HitTestBehavior.opaque,
                  child: ColoredBox(
                    key: const ValueKey('image-viewer-scrim'),
                    color: s.ink
                        ? Colors.white.withValues(alpha: .70)
                        : Colors.black.withValues(alpha: .60),
                  ),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: LayoutBuilder(builder: (context, constraints) {
                      if (constraints.maxHeight < 60) return _header(context);
                      final showTools = constraints.maxHeight >= 116;
                      return Column(
                        children: [
                          _header(context),
                          const SizedBox(height: 8),
                          Expanded(child: _imageViewport(context)),
                          if (showTools) ...[
                            const SizedBox(height: 8),
                            _footer(context),
                          ],
                        ],
                      );
                    }),
                  ),
                ),
              ],
            ),
          );
          return Semantics(
            container: true,
            explicitChildNodes: true,
            label: L10n.of(context).imageViewerTitle,
            child: CallbackShortcuts(
              bindings: _desktop
                  ? {
                      const SingleActivator(LogicalKeyboardKey.equal): () =>
                          _zoomAt(_zoom * 1.25, _viewport.center(Offset.zero)),
                      const SingleActivator(LogicalKeyboardKey.numpadAdd): () =>
                          _zoomAt(_zoom * 1.25, _viewport.center(Offset.zero)),
                      const SingleActivator(LogicalKeyboardKey.minus): () =>
                          _zoomAt(_zoom / 1.25, _viewport.center(Offset.zero)),
                      const SingleActivator(LogicalKeyboardKey.numpadSubtract):
                          () => _zoomAt(
                              _zoom / 1.25, _viewport.center(Offset.zero)),
                      const SingleActivator(LogicalKeyboardKey.keyR): () =>
                          _rotateQuarter(1),
                      const SingleActivator(LogicalKeyboardKey.keyR,
                          shift: true): () => _rotateQuarter(-1),
                      const SingleActivator(LogicalKeyboardKey.keyF): _fit,
                      const SingleActivator(LogicalKeyboardKey.digit0): _reset,
                    }
                  : const {},
              child: Focus(
                autofocus: true,
                child: FocusTraversalGroup(child: body),
              ),
            ),
          );
        }),
      );
}
