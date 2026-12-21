import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'theme.dart';
import 'lens.dart';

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
  int? pending;

  void change(int next) {
    if (next != widget.value && next >= 0 && next <= widget.divisions) {
      widget.onChanged(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final index = widget.value;
    void more() => change(index + 1);
    void less() => change(index - 1);
    return Semantics(
      slider: true,
      label: widget.label,
      value: widget.format(index),
      onIncrease: index < widget.divisions ? more : null,
      increasedValue: index < widget.divisions ? widget.format(index + 1) : null,
      onDecrease: index > 0 ? less : null,
      decreasedValue: index > 0 ? widget.format(index - 1) : null,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowRight): more,
          const SingleActivator(LogicalKeyboardKey.arrowUp): more,
          const SingleActivator(LogicalKeyboardKey.arrowLeft): less,
          const SingleActivator(LogicalKeyboardKey.arrowDown): less,
          const SingleActivator(LogicalKeyboardKey.home): () => change(0),
          const SingleActivator(LogicalKeyboardKey.end): () => change(widget.divisions),
        },
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowFocusHighlight: (v) => setState(() => focused = v),
          child: SizedBox(
            height: 46,
            child: LayoutBuilder(
              builder: (context, constraints) {
                const diameter = 36.0;
                final width = (constraints.maxWidth - diameter).clamp(1.0, double.infinity);
                int at(Offset p) =>
                    (((p.dx - diameter / 2) / width).clamp(0, 1) * widget.divisions).round();
                void dragTo(Offset p) {
                  pending = at(p);
                  if (!s.ink) change(pending!);
                }

                Widget handle(double t, double position) {
                  final x = position * width;
                  final thickness = s.ink ? 2.0 : 8.0;
                  final rail = BorderRadius.circular(12);
                  return Stack(
                    alignment: Alignment.centerLeft,
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        height: thickness,
                        decoration: BoxDecoration(
                          borderRadius: rail,
                          color: s.liquid ? const Color(0x88ffffff) : s.track,
                        ),
                      ),
                      Container(
                        height: s.ink ? 6 : thickness,
                        width: x + diameter / 2,
                        decoration: BoxDecoration(color: s.accent, borderRadius: rail),
                      ),
                      Positioned(
                        left: x,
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
                                      borderRadius: BorderRadius.circular(2),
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

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (e) => change(at(e.localPosition)),
                  onHorizontalDragStart: (e) {
                    if (!s.ink) setState(() => dragging = true);
                    dragTo(e.localPosition);
                  },
                  onHorizontalDragUpdate: (e) => dragTo(e.localPosition),
                  onHorizontalDragEnd: (_) {
                    if (s.ink && pending != null) change(pending!);
                    pending = null;
                    if (dragging) setState(() => dragging = false);
                  },
                  onHorizontalDragCancel: () {
                    pending = null;
                    if (dragging) setState(() => dragging = false);
                  },
                  child: AnxTween(
                    dragging || focused ? 1 : 0,
                    (t) => dragging
                        ? handle(t, index / widget.divisions)
                        : AnxTween(
                            index / widget.divisions,
                            (position) => handle(t, position),
                            ms: 155,
                          ),
                    ms: 125,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
