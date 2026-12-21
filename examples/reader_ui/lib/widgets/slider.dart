import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'theme.dart';
import 'lens.dart';
import 'controls.dart';
import '../l10n/generated/strings.dart';

/// Discrete values keep the thumb, stepper and spoken value in sync.
class AnxSlider extends StatefulWidget {
  const AnxSlider({
    required this.label,
    required this.value,
    required this.divisions,
    required this.format,
    required this.onChanged,
    super.key,
  }) : assert(value >= 0 && value <= divisions && divisions > 0);

  final String label;
  final int value, divisions;
  final String Function(int) format;
  final ValueChanged<int> onChanged;

  @override
  State<AnxSlider> createState() => _AnxSliderState();
}

class _AnxSliderState extends State<AnxSlider> {
  bool dragging = false, focused = false;
  int? pending, startValue;
  final _popup = OverlayPortalController();
  final _anchor = LayerLink();
  Timer? _closeTimer;
  bool _popupBelow = false;

  void _show() {
    _closeTimer?.cancel();
    final box = context.findRenderObject();
    if (box is RenderBox) {
      _popupBelow =
          box.localToGlobal(Offset.zero).dy <
          MediaQuery.paddingOf(context).top + 54;
    }
    if (!_popup.isShowing) _popup.show();
  }

  void _dismissLater() {
    _closeTimer?.cancel();
    _closeTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted && _popup.isShowing) _popup.hide();
    });
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    super.dispose();
  }

  void change(int next) {
    if (next != widget.value && next >= 0 && next <= widget.divisions) {
      widget.onChanged(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final index = widget.value;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final strings = Strings.of(context);
    void more() => change(index + 1);
    void less() => change(index - 1);
    return OverlayPortal(
      controller: _popup,
      overlayChildBuilder: (context) => CompositedTransformFollower(
        link: _anchor,
        targetAnchor: _popupBelow
            ? Alignment.bottomCenter
            : Alignment.topCenter,
        followerAnchor: _popupBelow
            ? Alignment.topCenter
            : Alignment.bottomCenter,
        offset: Offset(0, _popupBelow ? 6 : -6),
        showWhenUnlinked: false,
        child: Align(
          alignment: _popupBelow ? Alignment.topCenter : Alignment.bottomCenter,
          widthFactor: 1,
          heightFactor: 1,
          child: AnxStepper(
            key: const ValueKey('sliderStepper'),
            value: widget.format(pending ?? index),
            decrease: strings.decrease,
            increase: strings.increase,
            onDecrease: index > 0
                ? () {
                    less();
                    _dismissLater();
                  }
                : null,
            onIncrease: index < widget.divisions
                ? () {
                    more();
                    _dismissLater();
                  }
                : null,
          ),
        ),
      ),
      child: CompositedTransformTarget(
        link: _anchor,
        child: Semantics(
          slider: true,
          label: widget.label,
          value: widget.format(index),
          onIncrease: index < widget.divisions ? more : null,
          increasedValue: index < widget.divisions
              ? widget.format(index + 1)
              : null,
          onDecrease: index > 0 ? less : null,
          decreasedValue: index > 0 ? widget.format(index - 1) : null,
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowRight): rtl
                  ? less
                  : more,
              const SingleActivator(LogicalKeyboardKey.arrowUp): more,
              const SingleActivator(LogicalKeyboardKey.arrowLeft): rtl
                  ? more
                  : less,
              const SingleActivator(LogicalKeyboardKey.arrowDown): less,
              const SingleActivator(LogicalKeyboardKey.home): () => change(0),
              const SingleActivator(LogicalKeyboardKey.end): () =>
                  change(widget.divisions),
            },
            child: FocusableActionDetector(
              mouseCursor: SystemMouseCursors.click,
              onShowFocusHighlight: (v) => setState(() => focused = v),
              child: SizedBox(
                height: 46,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    const diameter = 36.0;
                    final width = (constraints.maxWidth - diameter).clamp(
                      1.0,
                      double.infinity,
                    );
                    int at(Offset p) {
                      final fraction = ((p.dx - diameter / 2) / width).clamp(
                        0,
                        1,
                      );
                      return ((rtl ? 1 - fraction : fraction) *
                              widget.divisions)
                          .round();
                    }

                    void dragTo(Offset p) {
                      final next = at(p);
                      if (pending == next) return;
                      setState(() => pending = next);
                      if (!s.ink) change(next);
                    }

                    Widget handle(double t, double position) {
                      final x = position * width;
                      final thickness = s.ink ? 2.0 : 8.0;
                      final rail = BorderRadius.circular(12);
                      return Stack(
                        alignment: AlignmentDirectional.centerStart,
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            height: thickness,
                            decoration: BoxDecoration(
                              borderRadius: rail,
                              color: s.liquid
                                  ? const Color(0x88ffffff)
                                  : s.track,
                            ),
                          ),
                          Container(
                            height: s.ink ? 6 : thickness,
                            width: x + diameter / 2,
                            decoration: BoxDecoration(
                              color: s.accent,
                              borderRadius: rail,
                            ),
                          ),
                          PositionedDirectional(
                            start: x,
                            child: Transform.scale(
                              scale: 1 + t * (s.liquid ? .2 : .08),
                              child: LensTouch(
                                t,
                                Offset(2 * position - 1, 0),
                                child: SizedBox(
                                  width: diameter,
                                  height: 26,
                                  child: AnxSurface(
                                    finish: Finish.handle,
                                    child: Center(
                                      child: Container(
                                        width: 3,
                                        height: 10,
                                        decoration: BoxDecoration(
                                          color: s.ink ? s.text : s.accent,
                                          borderRadius: BorderRadius.circular(
                                            2,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    }

                    void cancelDrag() {
                      if (!dragging) return;
                      final start = startValue;
                      if (!s.ink && start != null && pending != start) {
                        widget.onChanged(start);
                      }
                      setState(() {
                        pending = null;
                        startValue = null;
                        dragging = false;
                      });
                      _dismissLater();
                    }

                    return Listener(
                      // Flutter's accepted drag can deliver onEnd on pointer
                      // cancellation; handle the raw cancel first.
                      onPointerCancel: (_) => cancelDrag(),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (e) {
                          change(at(e.localPosition));
                          _show();
                          _dismissLater();
                        },
                        onHorizontalDragStart: (e) {
                          startValue = widget.value;
                          setState(() => dragging = true);
                          _show();
                          dragTo(e.localPosition);
                        },
                        onHorizontalDragUpdate: (e) => dragTo(e.localPosition),
                        onHorizontalDragEnd: (_) {
                          if (!dragging) return;
                          if (s.ink && pending != null) change(pending!);
                          setState(() {
                            pending = null;
                            startValue = null;
                            dragging = false;
                          });
                          _dismissLater();
                        },
                        onHorizontalDragCancel: cancelDrag,
                        child: AnxTween(
                          dragging || focused ? 1 : 0,
                          (t) => dragging
                              ? handle(t, (pending ?? index) / widget.divisions)
                              : AnxTween(
                                  index / widget.divisions,
                                  (position) => handle(t, position),
                                  ms: 155,
                                ),
                          ms: 125,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
