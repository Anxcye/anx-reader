import 'dart:math' as math;

import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// Height detents for the unified progressive drawer system.
enum SheetDetent { closed, half, full }

/// State controller for a [ProgressiveSheetHost].
class ProgressiveSheetController extends ChangeNotifier {
  ProgressiveSheetController({SheetDetent initialDetent = SheetDetent.closed})
      : _detent = initialDetent;

  SheetDetent _detent;
  SheetDetent get detent => _detent;

  bool get isOpen => _detent != SheetDetent.closed;
  bool get isFull => _detent == SheetDetent.full;

  void openHalf() => setDetent(SheetDetent.half);

  void openFull() => setDetent(SheetDetent.full);

  void close() => setDetent(SheetDetent.closed);

  void setDetent(SheetDetent next) {
    if (_detent == next) return;
    _detent = next;
    notifyListeners();
  }

  void toggleExpanded() {
    setDetent(
      _detent == SheetDetent.full ? SheetDetent.half : SheetDetent.full,
    );
  }
}

/// Hosts a persistent [reader] alongside a progressive [panel] that smoothly
/// transitions across [SheetDetent.closed], [SheetDetent.half] (~48%), and
/// [SheetDetent.full] (~94-100%) on narrow/medium screens, and adapts to a
/// resizable split pane on wide screens (`>= 840dp`).
class ProgressiveSheetHost extends StatefulWidget {
  const ProgressiveSheetHost({
    super.key,
    required this.reader,
    required this.panel,
    required this.detent,
    this.onDetentChanged,
    this.onDismissBackdrop,
    this.halfFraction = 0.48,
    this.fullFraction = 0.94,
    this.expandOnKeyboard = false,
    this.atBottomOnWide = false,
    this.eInkMode,
    this.panelWidth = 0,
    this.panelHeight = 280,
    this.onResize,
    this.headerTitle,
    this.headerLeading,
    this.headerTrailing,
    this.showBuiltInChrome = true,
    this.showGrabberWhenNoChrome = false,
    this.backdropKey,
    this.selectionAnchorRect,
  });

  final Widget reader;
  final Widget panel;
  final SheetDetent detent;
  final ValueChanged<SheetDetent>? onDetentChanged;
  final VoidCallback? onDismissBackdrop;
  final double halfFraction;
  final double fullFraction;
  final bool expandOnKeyboard;
  final bool atBottomOnWide;
  final bool? eInkMode;
  final double panelWidth;
  final double panelHeight;
  final ValueChanged<double>? onResize;
  final String? headerTitle;
  final Widget? headerLeading;
  final List<Widget>? headerTrailing;
  final bool showBuiltInChrome;
  final bool showGrabberWhenNoChrome;
  final Key? backdropKey;
  final Rect? selectionAnchorRect;

  static bool usesSplit(double width) => width >= 840;
  static bool isMediumWidth(double width) => width >= 600 && width < 840;

  static double effectiveWideWidth(double width, double preferred) =>
      (preferred > 0 ? preferred : width * 0.4)
          .clamp(360.0, math.min(520.0, math.max(360.0, width - 400)));

  static double computeReaderShiftUp({
    required Rect? selectionAnchorRect,
    required bool visible,
    required bool wide,
    required SheetDetent detent,
    required double maxHeight,
    required double sheetHeight,
    required double keyboard,
    required double safeTop,
    bool isFullVisual = false,
  }) {
    if (isFullVisual ||
        !visible ||
        wide ||
        detent != SheetDetent.half ||
        selectionAnchorRect == null ||
        selectionAnchorRect.isEmpty ||
        maxHeight <= 0) {
      return 0.0;
    }
    final exposedTopHeight =
        math.max(0.0, maxHeight - (sheetHeight + keyboard));
    if (exposedTopHeight <= safeTop + 40.0) {
      return 0.0;
    }
    final anchorTopPx = selectionAnchorRect.top.clamp(0.0, 1.0) * maxHeight;
    final anchorBottomPx =
        selectionAnchorRect.bottom.clamp(0.0, 1.0) * maxHeight;
    final desiredBottom = exposedTopHeight - 24.0;
    if (anchorBottomPx <= desiredBottom) {
      return 0.0;
    }
    final neededShift = anchorBottomPx - desiredBottom;
    final maxSafeShift = math.max(0.0, anchorTopPx - (safeTop + 16.0));
    final maxPossibleShift = math.max(0.0, sheetHeight + keyboard);
    return neededShift
        .clamp(0.0, math.min(maxPossibleShift, maxSafeShift))
        .toDouble();
  }

  @override
  State<ProgressiveSheetHost> createState() => _ProgressiveSheetHostState();
}

class _ProgressiveSheetHostState extends State<ProgressiveSheetHost> {
  double? _dragHeight;
  double _accumulatedOverscroll = 0;
  bool _collapsedInDrag = false;

  bool _effectiveEInk(BuildContext context) {
    if (widget.eInkMode != null) return widget.eInkMode!;
    return AnxEditorialTokens.of(context).isEInk;
  }

  double _targetFraction(double maxWidth, SheetDetent detent) {
    if (detent == SheetDetent.closed) return 0;
    if (ProgressiveSheetHost.isMediumWidth(maxWidth)) {
      return detent == SheetDetent.full ? 0.92 : 0.50;
    }
    return detent == SheetDetent.full
        ? widget.fullFraction.clamp(0.75, 1.0)
        : widget.halfFraction.clamp(0.40, 0.65);
  }

  void _dismiss() {
    if (widget.onDismissBackdrop != null) {
      widget.onDismissBackdrop!();
    } else {
      widget.onDetentChanged?.call(SheetDetent.closed);
    }
  }

  void _handleDragStart(DragStartDetails details, double currentHeight) {
    setState(() {
      _dragHeight = currentHeight;
    });
  }

  void _handleDragUpdate(
    DragUpdateDetails details,
    double availableHeight,
  ) {
    final base = _dragHeight ?? availableHeight * widget.halfFraction;
    final next = (base - details.delta.dy).clamp(0.0, availableHeight);
    setState(() {
      _dragHeight = next.toDouble();
    });
  }

  void _handleDragEnd(DragEndDetails details, double availableHeight) {
    final current = _dragHeight ?? availableHeight * widget.halfFraction;
    final velocityY = details.primaryVelocity ?? 0;
    final fraction = availableHeight > 0 ? current / availableHeight : 0.0;

    SheetDetent target;
    if (velocityY <= -550) {
      target = SheetDetent.full;
    } else if (velocityY >= 550) {
      target = widget.detent == SheetDetent.full
          ? SheetDetent.half
          : SheetDetent.closed;
    } else if (fraction >= 0.72) {
      target = SheetDetent.full;
    } else if (fraction >= 0.30) {
      target = SheetDetent.half;
    } else {
      target = SheetDetent.closed;
    }

    setState(() {
      _dragHeight = null;
    });
    if (target == SheetDetent.closed) {
      _dismiss();
    } else {
      widget.onDetentChanged?.call(target);
    }
  }

  bool _onInnerScrollNotification(
    ScrollNotification notification,
    bool disableDrag,
  ) {
    if (notification is ScrollEndNotification) {
      _accumulatedOverscroll = 0;
      _collapsedInDrag = false;
      return false;
    }
    if (disableDrag ||
        widget.detent == SheetDetent.closed ||
        _collapsedInDrag ||
        notification.metrics.axis != Axis.vertical) {
      return false;
    }

    void collapseStep() {
      _accumulatedOverscroll = 0;
      _collapsedInDrag = true;
      if (widget.detent == SheetDetent.full) {
        widget.onDetentChanged?.call(SheetDetent.half);
      } else {
        _dismiss();
      }
    }

    if (notification is OverscrollNotification && notification.overscroll < 0) {
      _accumulatedOverscroll += -notification.overscroll;
      if (_accumulatedOverscroll > 56) {
        collapseStep();
        return true;
      }
    } else if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null &&
        notification.metrics.pixels < notification.metrics.minScrollExtent - 56) {
      collapseStep();
      return true;
    }
    return false;
  }

  Widget _buildChrome(
    BuildContext context, {
    required AnxEditorialTokens tokens,
    required bool wide,
    required bool disableMotion,
    required double availableHeight,
    required double currentSheetHeight,
  }) {
    final isEInk = tokens.isEInk;
    final minTap = tokens.minTapTarget;
    final expanded = widget.detent == SheetDetent.full;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (wide || disableMotion)
          ? null
          : (d) => _handleDragStart(d, currentSheetHeight),
      onVerticalDragUpdate: (wide || disableMotion)
          ? null
          : (d) => _handleDragUpdate(d, availableHeight),
      onVerticalDragEnd: (wide || disableMotion)
          ? null
          : (d) => _handleDragEnd(d, availableHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!wide && !isEInk)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 2),
              child: Container(
                key: const ValueKey('progressive-sheet-grabber'),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.textSecondary.withValues(alpha: 0.32),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          SizedBox(
            height: isEInk ? 56 : 48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  if (widget.headerLeading != null) widget.headerLeading!,
                  if (widget.headerTitle != null)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          widget.headerTitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  if (widget.headerTrailing != null) ...widget.headerTrailing!,
                  if (!wide)
                    IconButton(
                      key: const ValueKey('progressive-sheet-toggle-btn'),
                      constraints: BoxConstraints(
                        minWidth: minTap,
                        minHeight: minTap,
                      ),
                      tooltip: expanded ? '收起半框' : '展开全框',
                      color: tokens.textPrimary,
                      icon: Icon(
                        expanded ? Icons.unfold_less : Icons.unfold_more,
                      ),
                      onPressed: () {
                        FocusManager.instance.primaryFocus?.unfocus();
                        widget.onDetentChanged?.call(
                          expanded ? SheetDetent.half : SheetDetent.full,
                        );
                      },
                    ),
                  IconButton(
                    key: const ValueKey('progressive-sheet-close-btn'),
                    constraints: BoxConstraints(
                      minWidth: minTap,
                      minHeight: minTap,
                    ),
                    tooltip: '关闭',
                    color: tokens.textPrimary,
                    icon: const Icon(Icons.close),
                    onPressed: _dismiss,
                  ),
                ],
              ),
            ),
          ),
          Divider(
            height: tokens.borderWidth,
            thickness: tokens.borderWidth,
            color: tokens.borderHairline,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = _effectiveEInk(context);
    final disableMotion = isEInk || MediaQuery.disableAnimationsOf(context);
    final visible = widget.detent != SheetDetent.closed;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final maxHeight = constraints.maxHeight;
        final wide = ProgressiveSheetHost.usesSplit(maxWidth);
        final medium = ProgressiveSheetHost.isMediumWidth(maxWidth);
        final mediaQuery = MediaQuery.of(context);
        final screenHeight = mediaQuery.size.height;
        final rawKeyboard = mediaQuery.viewInsets.bottom;
        final alreadyInsetByAncestor = rawKeyboard > 0 &&
            maxHeight <= (screenHeight - rawKeyboard + 2.0);
        final keyboard = alreadyInsetByAncestor ? 0.0 : rawKeyboard;
        final keyboardOpen = rawKeyboard > 0;
        final availableHeight = math.max(0.0, maxHeight - keyboard);

        final double sheetWidth;
        if (wide && !widget.atBottomOnWide) {
          sheetWidth = ProgressiveSheetHost.effectiveWideWidth(
            maxWidth,
            widget.panelWidth,
          );
        } else if (medium && !wide) {
          sheetWidth = math.min(560.0, maxWidth - 24);
        } else {
          sheetWidth = maxWidth;
        }

        final double sheetHeight;
        if (wide) {
          sheetHeight = widget.atBottomOnWide
              ? math.min(
                  availableHeight,
                  widget.panelHeight
                      .clamp(200.0, math.max(200.0, availableHeight - 320))
                      .toDouble(),
                )
              : availableHeight;
        } else if (_dragHeight != null && !disableMotion) {
          sheetHeight = _dragHeight!.clamp(0.0, availableHeight);
        } else if (keyboardOpen && widget.expandOnKeyboard && visible) {
          sheetHeight = availableHeight;
        } else {
          var targetHeight =
              availableHeight * _targetFraction(maxWidth, widget.detent);
          if (widget.detent == SheetDetent.full &&
              widget.fullFraction < 1.0 &&
              !alreadyInsetByAncestor) {
            final safeMax =
                math.max(0.0, availableHeight - mediaQuery.padding.top - 8.0);
            targetHeight = math.min(targetHeight, safeMax);
          }
          sheetHeight = targetHeight.clamp(0.0, availableHeight);
        }

        final isFullVisual = !wide &&
            ((sheetHeight / math.max(1.0, availableHeight)) >= 0.99 ||
                (widget.detent == SheetDetent.full &&
                    widget.fullFraction >= 1.0));
        final topRadius = (isEInk || wide || isFullVisual)
            ? 0.0
            : (widget.detent == SheetDetent.full ? 16.0 : tokens.sheetRadius);

        final panelLeft = (!wide && medium) ? (maxWidth - sheetWidth) / 2 : 0.0;
        final panelRight = wide ? 0.0 : (medium ? panelLeft : 0.0);

        final sheetSurface = Material(
          color: isEInk ? Colors.white : tokens.bgSurface,
          surfaceTintColor: Colors.transparent,
          elevation: (wide || isEInk) ? 0 : tokens.elevation,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(topRadius),
            ),
            side: isEInk
                ? BorderSide(
                    color: Colors.black,
                    width: tokens.borderWidth,
                  )
                : BorderSide(
                    color: tokens.borderHairline,
                    width: 0.8,
                  ),
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: !wide && isFullVisual,
            bottom: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.showBuiltInChrome)
                  _buildChrome(
                    context,
                    tokens: tokens,
                    wide: wide,
                    disableMotion: disableMotion,
                    availableHeight: availableHeight,
                    currentSheetHeight: sheetHeight,
                  )
                else if (widget.showGrabberWhenNoChrome && !wide && !isEInk)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragStart: disableMotion
                        ? null
                        : (d) => _handleDragStart(d, sheetHeight),
                    onVerticalDragUpdate: disableMotion
                        ? null
                        : (d) => _handleDragUpdate(d, availableHeight),
                    onVerticalDragEnd: disableMotion
                        ? null
                        : (d) => _handleDragEnd(d, availableHeight),
                    child: SizedBox(
                      height: 20,
                      child: Center(
                        child: Container(
                          key: const ValueKey('progressive-sheet-grabber'),
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                            color: tokens.textSecondary.withValues(alpha: 0.32),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (n) => _onInnerScrollNotification(
                      n,
                      wide || disableMotion,
                    ),
                    child: widget.panel,
                  ),
                ),
              ],
            ),
          ),
        );

        final showBackdrop = visible && !wide && !isFullVisual;
        final readerShiftUp = ProgressiveSheetHost.computeReaderShiftUp(
          selectionAnchorRect: widget.selectionAnchorRect,
          visible: visible,
          wide: wide,
          detent: widget.detent,
          maxHeight: maxHeight,
          sheetHeight: sheetHeight,
          keyboard: keyboard,
          safeTop: mediaQuery.padding.top,
          isFullVisual: isFullVisual,
        );

        return Stack(
          children: [
            Positioned.fill(
              right: visible && wide && !widget.atBottomOnWide ? sheetWidth : 0,
              bottom: visible && wide && widget.atBottomOnWide
                  ? sheetHeight + keyboard
                  : 0,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: readerShiftUp),
                duration: (disableMotion || _dragHeight != null)
                    ? Duration.zero
                    : const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                child: widget.reader,
                builder: (context, offset, child) => Transform.translate(
                  key: const ValueKey('progressive-sheet-reader-shift'),
                  offset: Offset(0, -offset),
                  child: child,
                ),
              ),
            ),
            if (showBackdrop)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                bottom: sheetHeight + keyboard,
                child: PointerInterceptor(
                  child: GestureDetector(
                    key: widget.backdropKey ??
                        const ValueKey('progressive-sheet-backdrop'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (widget.detent == SheetDetent.full) {
                        widget.onDetentChanged?.call(SheetDetent.half);
                      } else {
                        _dismiss();
                      }
                    },
                    onHorizontalDragStart: (_) {},
                    onHorizontalDragUpdate: (_) {},
                    onHorizontalDragEnd: (_) {},
                    onVerticalDragStart: (_) {},
                    onVerticalDragUpdate: (_) {},
                    onVerticalDragEnd: (_) {},
                    onLongPressStart: (_) {},
                    child: ColoredBox(
                      color: isEInk
                          ? Colors.transparent
                          : Colors.black.withAlpha(20),
                    ),
                  ),
                ),
              ),
            AnimatedPositioned(
              duration: (disableMotion || _dragHeight != null)
                  ? Duration.zero
                  : const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              left: wide ? null : panelLeft,
              right: panelRight,
              bottom: keyboard,
              width: wide ? sheetWidth : null,
              height: visible ? sheetHeight : 0,
              child: Offstage(
                offstage: !visible,
                child: TickerMode(
                  enabled: visible,
                  child: sheetSurface,
                ),
              ),
            ),
            if (visible && wide)
              Positioned(
                right: widget.atBottomOnWide ? 0 : sheetWidth - 4,
                bottom: widget.atBottomOnWide
                    ? sheetHeight + keyboard - 4
                    : keyboard,
                width: widget.atBottomOnWide ? maxWidth : 8,
                height: widget.atBottomOnWide ? 8 : sheetHeight,
                child: MouseRegion(
                  cursor: widget.atBottomOnWide
                      ? SystemMouseCursors.resizeRow
                      : SystemMouseCursors.resizeColumn,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanUpdate: widget.onResize == null
                        ? null
                        : (details) => widget.onResize!(
                              widget.atBottomOnWide
                                  ? -details.delta.dy
                                  : -details.delta.dx,
                            ),
                    child: Center(
                      child: widget.atBottomOnWide
                          ? Divider(
                              height: isEInk ? 1.5 : 1,
                              thickness: isEInk ? 1.5 : 1,
                              color: isEInk ? Colors.black : null,
                            )
                          : VerticalDivider(
                              width: isEInk ? 1.5 : 1,
                              thickness: isEInk ? 1.5 : 1,
                              color: isEInk ? Colors.black : null,
                            ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Presents a modal progressive sheet (Half ~48% -> Full ~94% on mobile,
/// side split pane on wide screens >= 840dp).
Future<T?> showProgressiveSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String? title,
  Widget? headerLeading,
  List<Widget>? headerTrailing,
  SheetDetent initialDetent = SheetDetent.half,
  double halfFraction = 0.48,
  double fullFraction = 0.94,
  bool expandOnKeyboard = false,
  bool showBuiltInChrome = true,
  ProgressiveSheetController? controller,
}) {
  final ownedController = controller == null;
  final effectiveController =
      controller ?? ProgressiveSheetController(initialDetent: initialDetent);
  if (!effectiveController.isOpen) {
    effectiveController.setDetent(
      initialDetent == SheetDetent.closed ? SheetDetent.half : initialDetent,
    );
  }

  return Navigator.of(context, rootNavigator: true)
      .push<T>(
        PageRouteBuilder<T>(
          opaque: false,
          barrierDismissible: false,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (routeContext, _, __) {
            return _ModalProgressiveSheetRoute<T>(
              controller: effectiveController,
              title: title,
              headerLeading: headerLeading,
              headerTrailing: headerTrailing,
              halfFraction: halfFraction,
              fullFraction: fullFraction,
              expandOnKeyboard: expandOnKeyboard,
              showBuiltInChrome: showBuiltInChrome,
              childBuilder: builder,
            );
          },
        ),
      )
      .whenComplete(() {
        if (ownedController) {
          effectiveController.dispose();
        }
      });
}

class _ModalProgressiveSheetRoute<T> extends StatefulWidget {
  const _ModalProgressiveSheetRoute({
    required this.controller,
    required this.childBuilder,
    this.title,
    this.headerLeading,
    this.headerTrailing,
    required this.halfFraction,
    required this.fullFraction,
    required this.expandOnKeyboard,
    required this.showBuiltInChrome,
  });

  final ProgressiveSheetController controller;
  final WidgetBuilder childBuilder;
  final String? title;
  final Widget? headerLeading;
  final List<Widget>? headerTrailing;
  final double halfFraction;
  final double fullFraction;
  final bool expandOnKeyboard;
  final bool showBuiltInChrome;

  @override
  State<_ModalProgressiveSheetRoute<T>> createState() =>
      _ModalProgressiveSheetRouteState<T>();
}

class _ModalProgressiveSheetRouteState<T>
    extends State<_ModalProgressiveSheetRoute<T>> {
  double _wideWidth = 440;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant _ModalProgressiveSheetRoute<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (widget.controller.detent == SheetDetent.closed) {
      _closeModal();
    }
  }

  void _closeModal() {
    if (_closing || !mounted) return;
    _closing = true;
    widget.controller.close();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        return PopScope(
          canPop: widget.controller.detent != SheetDetent.full,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) {
              if (!_closing) {
                _closing = true;
                widget.controller.close();
              }
              return;
            }
            if (widget.controller.detent == SheetDetent.full) {
              widget.controller.openHalf();
            }
          },
          child: Material(
            type: MaterialType.transparency,
            child: ProgressiveSheetHost(
              detent: widget.controller.detent,
              halfFraction: widget.halfFraction,
              fullFraction: widget.fullFraction,
              expandOnKeyboard: widget.expandOnKeyboard,
              showBuiltInChrome: widget.showBuiltInChrome,
              showGrabberWhenNoChrome: !widget.showBuiltInChrome,
              panelWidth: _wideWidth,
              headerTitle: widget.title,
              headerLeading: widget.headerLeading,
              headerTrailing: widget.headerTrailing,
              onResize: (delta) {
                setState(() {
                  _wideWidth = (_wideWidth + delta).clamp(360.0, 520.0);
                });
              },
              onDetentChanged: (next) {
                if (next == SheetDetent.closed) {
                  _closeModal();
                } else {
                  widget.controller.setDetent(next);
                }
              },
              onDismissBackdrop: _closeModal,
              reader: Builder(
                builder: (context) {
                  final wide = ProgressiveSheetHost.usesSplit(
                    MediaQuery.sizeOf(context).width,
                  );
                  final isEInk = AnxEditorialTokens.of(context).isEInk;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _closeModal,
                    child: ColoredBox(
                      color: (isEInk || !wide)
                          ? Colors.transparent
                          : Colors.black.withAlpha(32),
                    ),
                  );
                },
              ),
              panel: widget.childBuilder(context),
            ),
          ),
        );
      },
    );
  }
}
