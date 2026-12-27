import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'controls.dart';
import 'material_surface.dart';
import 'line_icon.dart';
import 'theme.dart';

typedef AnxPopoverBuilder =
    Widget Function(BuildContext context, VoidCallback action);

/// Keeps the trigger in the page and the menu in the same route's overlay.
/// Position and available height are recalculated on scroll or window resize.
class AnxPopover extends StatefulWidget {
  const AnxPopover({
    required this.anchorBuilder,
    required this.contentBuilder,
    required this.dismissLabel,
    required this.label,
    this.width = 274,
    this.preferredHeight = 360,
    this.showDismissButton = false,
    super.key,
  });
  final AnxPopoverBuilder anchorBuilder, contentBuilder;
  final String dismissLabel, label;
  final double width, preferredHeight;
  final bool showDismissButton;

  @override
  State<AnxPopover> createState() => _AnxPopoverState();
}

class _AnxPopoverState extends State<AnxPopover>
    with SingleTickerProviderStateMixin {
  final _portal = OverlayPortalController();
  final _scope = FocusScopeNode(
    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
  );
  FocusNode? _restore;
  late final AnimationController _animation;

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 230),
      reverseDuration: const Duration(milliseconds: 145),
    );
  }

  bool _closing = false;

  void _show() {
    if (_portal.isShowing) return;
    _restore = FocusManager.instance.primaryFocus;
    _closing = false;
    setState(_portal.show);
    if (AnxMaterial.motion(context)) {
      _animation.forward(from: 0);
    } else {
      _animation.value = 1;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _portal.isShowing && !_closing) _scope.nextFocus();
    });
  }

  void _hide() {
    if (_closing || !_portal.isShowing) return;
    _closing = true;
    void finish() {
      if (!mounted) return;
      setState(_portal.hide);
      if (_restore?.context != null) _restore?.requestFocus();
      _restore = null;
    }

    if (AnxMaterial.motion(context)) {
      _animation.reverse().then((_) => finish());
    } else {
      finish();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    _scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_portal.isShowing,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _hide();
    },
    child: OverlayPortal.overlayChildLayoutBuilder(
      controller: _portal,
      overlayChildBuilder: _overlay,
      child: widget.anchorBuilder(context, _show),
    ),
  );

  Widget _menuContent(BuildContext context, AnxTheme s, double maxHeight) {
    final body = widget.contentBuilder(context, _hide);
    if (!widget.showDismissButton) {
      return SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.all(9),
        child: body,
      );
    }
    final header = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 4, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: type(13, color: s.secondary, weight: 600),
            ),
          ),
          AnxPress(
            label: widget.dismissLabel,
            onTap: _hide,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: AnxLineIcon(AnxGlyph.close, size: 20, color: s.text),
              ),
            ),
          ),
        ],
      ),
    );
    if (maxHeight < MediaQuery.textScalerOf(context).scale(120)) {
      return SingleChildScrollView(
        primary: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [header, body]),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        header,
        Flexible(
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(9, 0, 9, 9),
            child: body,
          ),
        ),
      ],
    );
  }

  Widget _overlay(BuildContext context, OverlayChildLayoutInfo info) {
    final s = AnxTheme.of(context);
    final anchor = MatrixUtils.transformRect(
      info.childPaintTransform,
      Offset.zero & info.childSize,
    );
    final size = info.overlaySize;
    // SafeArea removes padding for descendants, but this child lives in the overlay.
    final media = MediaQueryData.fromView(View.of(context));
    final inset = media.padding + media.viewInsets + const EdgeInsets.all(12);
    final width = math.min(
      widget.width,
      math.max(0.0, size.width - inset.horizontal),
    );
    final right = Directionality.of(context) == TextDirection.ltr;
    final left = (right ? anchor.right - width : anchor.left).clamp(
      inset.left,
      math.max(inset.left, size.width - inset.right - width),
    );
    const gap = 7.0;
    // A keyboard, resize or ancestor scroll may leave only part of the
    // anchor in the visible viewport. Clamp both edges before choosing a side.
    final safeTop = math.min(size.height, inset.top);
    final safeBottom = math.max(safeTop, size.height - inset.bottom);
    final available = safeBottom - safeTop;
    final anchorTop = anchor.top.clamp(safeTop, safeBottom);
    final anchorBottom = anchor.bottom.clamp(safeTop, safeBottom);
    final aboveEnd = (anchorTop - gap).clamp(safeTop, safeBottom);
    final belowStart = (anchorBottom + gap).clamp(safeTop, safeBottom);
    final below = safeBottom - belowStart;
    final above = aboveEnd - safeTop;
    final flip = below < widget.preferredHeight && above > below;
    final sideHeight = flip ? above : below;
    // When neither side offers room for usable controls, center a short
    // menu in the remaining viewport rather than extending under the keyboard.
    final centered = sideHeight < math.min(100, available * .6);
    final maxHeight = math.min(
      widget.preferredHeight,
      centered ? available * .9 : sideHeight,
    );
    if (maxHeight < 24 || width < 48) {
      // There is no usable area for a visible menu. Do not leave an invisible
      // popup blocking interaction; restore the anchor's focus after this frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _hide();
      });
    }
    final pivot = Alignment(
      (2 * (anchor.center.dx - left) / math.max(1, width) - 1).clamp(-1.0, 1.0),
      centered
          ? 0
          : flip
          ? 1
          : -1,
    );
    final radius = s.corners(23);
    final menu = Semantics(
      scopesRoute: true,
      namesRoute: true,
      label: widget.label,
      explicitChildNodes: true,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _hide,
          const SingleActivator(LogicalKeyboardKey.arrowDown): _scope.nextFocus,
          const SingleActivator(LogicalKeyboardKey.arrowUp):
              _scope.previousFocus,
        },
        child: FocusScope(
          node: _scope,
          autofocus: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: s.ink
                  ? null
                  : [
                      BoxShadow(
                        color: const Color(
                          0xff00091c,
                        ).withValues(alpha: s.dark ? .28 : .12),
                        blurRadius: 32,
                        offset: const Offset(0, 10),
                      ),
                      const BoxShadow(
                        color: Color(0x0c061327),
                        blurRadius: 5,
                        offset: Offset(0, 2),
                      ),
                    ],
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: AnxMaterialBackdrop(
                radius: radius,
                bend: 7,
                dim: s.dark ? .18 : 0,
                fallbackSigma: 12,
                child: Container(
                  decoration: BoxDecoration(
                    color: AnxMaterial.tint(
                      context,
                      opacity: s.dark ? .84 : .78,
                    ),
                    border: Border.all(color: s.line, width: s.ink ? 1.4 : 1),
                    borderRadius: radius,
                  ),
                  child: _menuContent(context, s, maxHeight),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        ModalBarrier(
          onDismiss: _hide,
          semanticsLabel: widget.dismissLabel,
          color: s.ink ? null : const Color(0x09041528),
        ),
        if (maxHeight >= 24 && width >= 48)
          Positioned(
            left: left.toDouble(),
            width: width,
            top: centered
                ? safeTop + (available - maxHeight) / 2
                : flip
                ? null
                : belowStart.toDouble(),
            bottom: (!centered && flip) ? size.height - aboveEnd : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: !AnxMaterial.motion(context)
                  ? menu
                  : AnimatedBuilder(
                      animation: _animation,
                      child: menu,
                      builder: (_, child) {
                        final t = AnxMotion.settle.transform(_animation.value);
                        final solid =
                            AnxMaterial.of(context) == AnxOptics.solid;
                        final scaled = Transform.scale(
                          alignment: pivot,
                          scale: solid ? .88 + .12 * t : .30 + .70 * t,
                          child: child,
                        );
                        // An opacity saveLayer would isolate the live backdrop
                        // while opening. Grow the glass from its anchor instead.
                        return solid
                            ? Opacity(opacity: t, child: scaled)
                            : scaled;
                      },
                    ),
            ),
          ),
      ],
    );
  }
}
