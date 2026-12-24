import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'theme.dart';

/// Integer wheels are keyed by decimal place, so carrying never moves the
/// units column. A second edit starts from the current fractional rotations.
class AnxNumber extends StatelessWidget {
  const AnxNumber(this.value, {required this.style, super.key})
    : assert(value >= 0);
  final int value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final digits = style.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    if (!AnxTheme.of(context).motion) return Text('$value', style: digits);
    return _Wheels(value: value, style: digits);
  }
}

class _Wheels extends StatefulWidget {
  const _Wheels({required this.value, required this.style});
  final int value;
  final TextStyle style;
  @override
  State<_Wheels> createState() => _WheelsState();
}

class _WheelsState extends State<_Wheels> with SingleTickerProviderStateMixin {
  late final roll = AnimationController(vsync: this, duration: AnxMotion.roll);
  List<double> start = [], end = [];
  double initialWidth = 0;
  int get width => widget.value.toString().length;
  double get phase => AnxMotion.settle.transform(roll.value);
  double at(int i) => start[i] + (end[i] - start[i]) * phase;
  double get places => initialWidth + (width - initialWidth) * phase;

  @override
  void didUpdateWidget(_Wheels oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value == widget.value) return;
    final before = oldWidget.value.toString();
    final after = widget.value.toString();
    final rising = widget.value > oldWidget.value;
    initialWidth = roll.isAnimating
        ? initialWidth + (before.length - initialWidth) * phase
        : before.length.toDouble();
    final count = math.max(initialWidth.ceil(), width);
    int digit(String s, int i) =>
        i >= s.length ? 0 : int.parse(s[s.length - 1 - i]);
    start = List.generate(count, (i) {
      if (roll.isAnimating && i < start.length) return at(i) % 10;
      return digit(before, i).toDouble();
    });
    end = List.generate(count, (i) {
      final target = digit(after, i).toDouble();
      final delta = target - start[i];
      if (delta.abs() < 1) return target;
      if (rising && delta < 0) return target + 10;
      if (!rising && delta > 0) return target - 10;
      return target;
    });
    roll.forward(from: 0);
  }

  @override
  void dispose() {
    roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: roll,
    builder: (context, _) {
      if (!roll.isAnimating) {
        return Text('${widget.value}', style: widget.style);
      }
      return Semantics(
        label: '${widget.value}',
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            for (var i = start.length - 1; i >= 0; i--)
              _digit(at(i), (places - i).clamp(0, 1)),
          ],
        ),
      );
    },
  );

  Widget _digit(double position, double width) {
    final base = position.floor();
    return ClipRect(
      child: Align(
        widthFactor: width,
        heightFactor: 1,
        child: Stack(
          children: [
            for (final n in [base, base + 1])
              FractionalTranslation(
                translation: Offset(0, n - position),
                child: Text('${n % 10}', style: widget.style),
              ),
          ],
        ),
      ),
    );
  }
}
