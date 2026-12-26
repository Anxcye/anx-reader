import 'dart:math' as math;
import 'package:flutter/widgets.dart';

import 'controls.dart';
import 'line_icon.dart';
import 'theme.dart';

class AnxRating extends StatelessWidget {
  const AnxRating({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.halfStars = true,
    this.allowClear = true,
  }) : assert(value >= 0 && value <= 5);
  final String label;
  final double value;
  final bool halfStars, allowClear;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    Widget target(double score) => Expanded(
      child: AnxPress(
        label: '$label ${score.toStringAsFixed(score % 1 == 0 ? 0 : 1)}/5',
        selected: score == value,
        onTap: onChanged == null
            ? null
            : () => onChanged!(allowClear && score == value ? 0 : score),
        child: const SizedBox.expand(),
      ),
    );
    return Semantics(
      label: onChanged == null ? label : null,
      value: onChanged == null ? "$value/5" : null,
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            for (var i = 0; i < 5; i++)
              Expanded(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnxLineIcon(AnxGlyph.star, size: 22, color: s.secondary),
                    AnxTween(
                      (value - i).clamp(0.0, 1.0),
                      (t) => SizedBox.square(
                        dimension: 22,
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: ClipRect(
                            child: Align(
                              widthFactor: t,
                              alignment: AlignmentDirectional.centerStart,
                              child: AnxLineIcon(
                                AnxGlyph.starFilled,
                                size: 22,
                                color: s.accent,
                              ),
                            ),
                          ),
                        ),
                      ),
                      ms: 160,
                    ),
                    if (onChanged != null)
                      Row(
                        children: [
                          if (halfStars) target(i + .5),
                          target(i + 1.0),
                        ],
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class AnxPagination extends StatelessWidget {
  const AnxPagination({
    super.key,
    required this.index,
    required this.count,
    required this.previousLabel,
    required this.nextLabel,
    required this.onChanged,
  }) : assert(index >= 0 && index < count);
  final int index, count;
  final String previousLabel, nextLabel;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    Widget arrow(bool next) {
      final target = index + (next ? 1 : -1);
      final enabled = target >= 0 && target < count;
      return AnxPress(
        label: next ? nextLabel : previousLabel,
        onTap: enabled ? () => onChanged(target) : null,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: AnxLineIcon(
              next != rtl ? AnxGlyph.right : AnxGlyph.left,
              size: 19,
              color: enabled ? s.text : s.track,
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        arrow(false),
        Expanded(
          child: Center(
            child: AnxSwap(
              value: index,
              child: Text(
                '${index + 1} / $count',
                style: type(14, color: s.text, weight: 600),
              ),
            ),
          ),
        ),
        arrow(true),
      ],
    );
  }
}

/// Null progress uses a stationary marker when animation is disabled.
class AnxProgress extends StatefulWidget {
  const AnxProgress({
    super.key,
    required this.label,
    this.value,
    this.trackColor,
    this.trackKey,
    this.fillKey,
  }) : assert(value == null || (value >= 0 && value <= 1));
  final String label;
  final double? value;
  final Color? trackColor;
  final Key? trackKey, fillKey;
  @override
  State<AnxProgress> createState() => _ProgressState();
}

class _ProgressState extends State<AnxProgress>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  );
  void sync() {
    if (AnxTheme.of(context).motion && widget.value == null) {
      if (!controller.isAnimating) controller.repeat();
    } else {
      controller.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sync();
  }

  @override
  void didUpdateWidget(AnxProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    sync();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final value = widget.value;
    Widget bar(double fraction, double alignment) => FractionallySizedBox(
      widthFactor: fraction,
      alignment: AlignmentDirectional(alignment, 0),
      child: ColoredBox(key: widget.fillKey, color: s.accent),
    );
    return Semantics(
      label: widget.label,
      value: value == null ? null : '${(100 * value).round()}%',
      child: Container(
        key: widget.trackKey,
        height: s.ink ? 8 : 6,
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: s.ink ? s.panel : widget.trackColor ?? s.wash,
          border: s.ink ? Border.all(color: s.text) : null,
          borderRadius: s.corners(6),
        ),
        child: value != null
            ? AnxTween(value, (v) => bar(v, -1))
            : !s.motion
            ? bar(.32, 0)
            : AnimatedBuilder(
                animation: controller,
                builder: (_, _) =>
                    bar(.32, -math.cos(controller.value * 2 * math.pi)),
              ),
      ),
    );
  }
}

class AnxRing extends StatelessWidget {
  const AnxRing({
    super.key,
    required this.value,
    required this.label,
    required this.child,
    this.size = 88,
  }) : assert(value >= 0 && value <= 1),
       assert(size > 0);
  final double value, size;
  final String label;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return Semantics(
      label: label,
      value: '${(value * 100).round()}%',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: AnxTween(
          value,
          (t) => CustomPaint(
            painter: _RingPainter(t, s.accent, s.ink ? s.text : s.wash, s.ink),
            child: Center(child: child),
          ),
          ms: 320,
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.value, this.color, this.track, this.ink);
  final double value;
  final Color color, track;
  final bool ink;
  @override
  void paint(Canvas canvas, Size size) {
    final width = size.shortestSide * .095;
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ink ? 1 : width
      ..color = track;
    canvas.drawOval(rect, paint);
    if (value > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        value * 2 * math.pi,
        false,
        paint
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      value != old.value ||
      color != old.color ||
      track != old.track ||
      ink != old.ink;
}

/// The relative widths represent the proportions, including zero totals.
class AnxProportions extends StatelessWidget {
  const AnxProportions({super.key, required this.values, required this.label});
  final List<double> values;
  final String label;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    assert(values.every((v) => v >= 0 && v.isFinite));
    final total = values.fold(0.0, (a, b) => a + b);
    return Semantics(
      label: label,
      value: total == 0
          ? '0'
          : values.map((v) => '${(v * 100 / total).round()}%').join(' / '),
      child: ClipRRect(
        borderRadius: s.corners(8),
        child: SizedBox(
          height: 10,
          child: ColoredBox(
            color: s.ink ? s.panel : s.wash,
            child: Row(
              children: [
                for (final (i, v) in values.indexed)
                  if (v > 0)
                    Expanded(
                      flex: math.max(1, (v / total * 100000).round()),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Color.lerp(
                            s.accent,
                            s.panel,
                            .72 * i / math.max(1, values.length - 1),
                          ),
                          border: s.ink ? Border.all(color: s.text) : null,
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
