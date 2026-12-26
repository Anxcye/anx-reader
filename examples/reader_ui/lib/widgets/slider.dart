import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'theme.dart';
import 'lens.dart';
import 'controls.dart';
import '../l10n/generated/strings.dart';

/// Discrete values keep the thumb, stepper and spoken value in sync.
class AnxSlider extends StatelessWidget {
  const AnxSlider({
    required this.label,
    required this.value,
    required this.divisions,
    required this.format,
    required this.onChanged,
    this.decreaseLabel,
    this.increaseLabel,
    super.key,
  }) : assert(value >= 0 && value <= divisions && divisions > 0);

  final String label;
  final String? decreaseLabel, increaseLabel;
  final int value, divisions;
  final String Function(int) format;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => AnxContinuousSlider(
    label: label,
    value: value.toDouble(),
    max: divisions.toDouble(),
    divisions: divisions,
    format: (v) => format(v.round()),
    onChanged: (v) => onChanged(v.round()),
    decreaseLabel: decreaseLabel,
    increaseLabel: increaseLabel,
  );
}

/// Use onChanged for preview and onChangeEnd for work such as seeking.
/// On ink displays, only the thumb previews the value until release.
class AnxContinuousSlider extends StatefulWidget {
  const AnxContinuousSlider({
    super.key,
    required this.label,
    required this.value,
    required this.format,
    this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.onChangeStart,
    this.onChangeEnd,
    this.decreaseLabel,
    this.increaseLabel,
  }) : assert(min < max && value >= min && value <= max),
       assert(onChanged != null || onChangeEnd != null),
       assert(divisions == null || divisions > 0);

  final String label;
  final String? decreaseLabel, increaseLabel;
  final double value, min, max;
  final int? divisions;
  final String Function(double) format;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeStart, onChangeEnd;

  @override
  State<AnxContinuousSlider> createState() => _AnxSliderState();
}

class _AnxSliderState extends State<AnxContinuousSlider> {
  bool dragging = false, focused = false;
  double? pending, startValue;
  double get range => widget.max - widget.min;
  double fraction(double v) => ((v - widget.min) / range).clamp(0, 1);
  double fromFraction(double t) {
    final n = widget.divisions;
    final f = t.clamp(0.0, 1.0);
    final snapped = n == null ? f : (f * n).round() / n;
    if (snapped == 1) return widget.max;
    return widget.min + range * snapped;
  }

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

  void change(double next) {
    if (next != widget.value) widget.onChanged?.call(next);
  }

  void commit(double next) {
    widget.onChangeStart?.call(widget.value);
    change(next);
    widget.onChangeEnd?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final hasBackdrop =
        s.liquid &&
        context.dependOnInheritedWidgetOfExactType<AnxBackdrop>() != null;
    final index = widget.value;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final step = 1 / (widget.divisions ?? 100);
    final higher = fromFraction(fraction(index) + step);
    final lower = fromFraction(fraction(index) - step);
    void more() => commit(higher);
    void less() => commit(lower);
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
            decrease:
                widget.decreaseLabel ??
                Localizations.of<Strings>(context, Strings)?.decrease ??
                '−',
            increase:
                widget.increaseLabel ??
                Localizations.of<Strings>(context, Strings)?.increase ??
                '+',
            onDecrease: index > widget.min
                ? () {
                    less();
                    _dismissLater();
                  }
                : null,
            onIncrease: index < widget.max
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
          onIncrease: index < widget.max ? more : null,
          increasedValue: index < widget.max ? widget.format(higher) : null,
          onDecrease: index > widget.min ? less : null,
          decreasedValue: index > widget.min ? widget.format(lower) : null,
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
              const SingleActivator(LogicalKeyboardKey.home): () =>
                  commit(widget.min),
              const SingleActivator(LogicalKeyboardKey.end): () =>
                  commit(widget.max),
            },
            child: FocusableActionDetector(
              mouseCursor: SystemMouseCursors.click,
              onShowFocusHighlight: (v) => setState(() => focused = v),
              child: SizedBox(
                height: 46,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final diameter = s.study == null
                        ? 36.0
                        : s.paper
                        ? 18.0
                        : 24.0;
                    final width = (constraints.maxWidth - diameter).clamp(
                      1.0,
                      double.infinity,
                    );
                    double at(Offset p) {
                      final t = ((p.dx - diameter / 2) / width).clamp(0.0, 1.0);
                      return fromFraction(rtl ? 1 - t : t);
                    }

                    void dragTo(Offset p) {
                      final next = at(p);
                      if (pending == next) return;
                      setState(() => pending = next);
                      if (!s.ink) change(next);
                    }

                    Widget handle(double t, double position) {
                      final x = position * width;
                      final thickness = s.ink || s.paper
                          ? 2.0
                          : s.study != null
                          ? 4.0
                          : 8.0;
                      final rail = s.corners(12);
                      return Stack(
                        alignment: AlignmentDirectional.centerStart,
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            height: thickness,
                            decoration: BoxDecoration(
                              borderRadius: rail,
                              color: hasBackdrop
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
                                  height: s.study == null ? 26 : diameter,
                                  child: s.study != null
                                      ? DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: s.airy ? s.accent : s.panel,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: s.accent,
                                              width: s.paper ? 2 : 1.4,
                                            ),
                                            boxShadow: s.ink || s.paper
                                                ? null
                                                : [
                                                    BoxShadow(
                                                      color: s.text.withValues(
                                                        alpha: .16,
                                                      ),
                                                      blurRadius: 7,
                                                      offset: const Offset(
                                                        0,
                                                        2,
                                                      ),
                                                    ),
                                                  ],
                                          ),
                                        )
                                      : AnxSurface(
                                          finish: Finish.handle,
                                          child: Center(
                                            child: Container(
                                              width: 3,
                                              height: 10,
                                              decoration: BoxDecoration(
                                                color: s.ink
                                                    ? s.text
                                                    : s.accent,
                                                borderRadius:
                                                    BorderRadius.circular(2),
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
                        widget.onChanged?.call(
                          start.clamp(widget.min, widget.max),
                        );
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
                          commit(at(e.localPosition));
                          _show();
                          _dismissLater();
                        },
                        onHorizontalDragStart: (e) {
                          startValue = widget.value;
                          widget.onChangeStart?.call(widget.value);
                          setState(() => dragging = true);
                          _show();
                          dragTo(e.localPosition);
                        },
                        onHorizontalDragUpdate: (e) => dragTo(e.localPosition),
                        onHorizontalDragEnd: (_) {
                          if (!dragging) return;
                          final end = (pending ?? index).clamp(
                            widget.min,
                            widget.max,
                          );
                          if (s.ink) change(end);
                          widget.onChangeEnd?.call(end);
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
                              ? handle(t, fraction(pending ?? index))
                              : AnxTween(
                                  fraction(index),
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
