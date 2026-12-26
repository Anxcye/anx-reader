import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'controls.dart';
import 'theme.dart';

/// The highlighted column and its callout share a fractional x coordinate.
/// Only horizontal drags are claimed, so the host list can scroll vertically.
class AnxBarChart extends StatelessWidget {
  const AnxBarChart({
    required this.points,
    required this.labels,
    required this.selected,
    required this.onSelect,
    required this.describe,
    this.onCommit,
    this.height = 138,
    super.key,
  }) : assert(points.length > 0 && labels.length == points.length),
       assert(selected >= 0 && selected < points.length),
       assert(height >= 80);

  final List<int> points;
  final List<String> labels;
  final int selected;
  final double height;
  final ValueChanged<int> onSelect;
  final ValueChanged<int>? onCommit;
  final String Function(int index) describe;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final max = math.max(1, points.reduce(math.max));
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final n = points.length;
    void move(int i) => onSelect(i.clamp(0, n - 1));
    void activate(int i) {
      onSelect(i);
      onCommit?.call(i);
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            move(selected + (rtl ? 1 : -1)),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            move(selected + (rtl ? -1 : 1)),
        if (onCommit != null)
          const SingleActivator(LogicalKeyboardKey.enter): () =>
              onCommit!(selected),
        const SingleActivator(LogicalKeyboardKey.home): () => move(0),
        const SingleActivator(LogicalKeyboardKey.end): () => move(n - 1),
      },
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          if (width <= 0) return const SizedBox.shrink();
          final step = width / n;
          final stride = n <= 7
              ? 1
              : n > 12
              ? 5
              : width < 420
              ? 2
              : 1;
          final barWidth = math.min(32.0, step * (n <= 7 ? .58 : .65));
          final value = describe(selected);
          final calloutWidth = math.min(
            width,
            (value.length * 8.0 + 32).clamp(94.0, 184.0),
          );
          final position = (selected + .5) / n;
          void pick(double x) => move(((rtl ? width - x : x) / step).floor());
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (e) => pick(e.localPosition.dx),
            onHorizontalDragUpdate: (e) => pick(e.localPosition.dx),
            child: SizedBox(
              height: height + 64,
              child: Stack(
                children: [
                  for (final y in [1.0, .67, .34, 0.0])
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 28 + height * y,
                      child: ColoredBox(
                        color: s.ink ? s.panel : s.line,
                        child: const SizedBox(height: 1),
                      ),
                    ),
                  Positioned.fill(
                    bottom: 28,
                    child: IgnorePointer(
                      child: AnxTween(
                        position,
                        (t) => Stack(
                          children: [
                            PositionedDirectional(
                              start: t * width - .75,
                              top: 26,
                              bottom: 0,
                              child: ColoredBox(
                                color: s.ink ? s.text : s.tint(.45),
                                child: const SizedBox(width: 1.5),
                              ),
                            ),
                            PositionedDirectional(
                              start: (t * width - calloutWidth / 2).clamp(
                                0.0,
                                width - calloutWidth,
                              ),
                              top: 0,
                              child: Container(
                                key: const ValueKey('chart-callout'),
                                height: 28,
                                width: calloutWidth,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: s.accent,
                                  borderRadius: s.corners(12),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    value,
                                    style: type(
                                      13,
                                      weight: 660,
                                      color: s.onAccent,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        ms: 135,
                      ),
                    ),
                  ),
                  Positioned.fill(
                    top: 32,
                    bottom: 28,
                    child: Row(
                      children: [
                        for (final (i, v) in points.indexed)
                          Expanded(
                            child: AnxPress(
                              label: describe(i),
                              selected: selected == i,
                              onTap: () => activate(i),
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: AnxTween(
                                  v / max,
                                  (level) => AnxTween(
                                    i == selected ? 1 : 0,
                                    (t) => Container(
                                      width: barWidth * (.93 + .07 * t),
                                      height: math.max(2, height * level),
                                      decoration: BoxDecoration(
                                        color: Color.lerp(
                                          s.tint(s.dark ? .32 : .23),
                                          s.accent,
                                          t,
                                        ),
                                        borderRadius: s.corners(8, scale: .4),
                                        border: s.ink
                                            ? Border.all(color: s.text)
                                            : null,
                                      ),
                                    ),
                                    ms: 145,
                                  ),
                                  ms: 365,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  for (int i = 0; i < n; i += stride)
                    PositionedDirectional(
                      start: (i * step).clamp(
                        0,
                        math.max(0.0, width - step * stride),
                      ),
                      width: step * stride,
                      bottom: 0,
                      height: 22,
                      child: Align(
                        alignment: stride == 1
                            ? Alignment.center
                            : AlignmentDirectional.centerStart,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            labels[i],
                            style: type(
                              12,
                              color: selected == i ? s.accent : s.secondary,
                              weight: selected == i ? 710 : 480,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
