import 'package:flutter/widgets.dart';
import 'controls.dart';
import 'line_icon.dart';
import 'theme.dart';

typedef AnxDestination = (String id, String label, AnxGlyph glyph);

class AnxNavigation extends StatelessWidget {
  const AnxNavigation({
    super.key,
    required this.items,
    required this.current,
    required this.onSelect,
    this.wide = false,
  }) : assert(items.length > 1);
  final List<AnxDestination> items;
  final int current;
  final ValueChanged<int> onSelect;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final verticalLabels = wide || items.length > 3;

    Widget destination(int index, double position) {
      final (id, label, glyph) = items[index];
      final active = index == current;
      final strength = (1 - (position - index).abs()).clamp(0.0, 1.0);
      final color = Color.lerp(s.secondary, s.onAccent, strength)!;
      return AnxPress(
        label: label,
        selected: active,
        onTap: () => onSelect(index),
        radius: 24,
        key: ValueKey('tab-$id'),
        child: Container(
          alignment: Alignment.center,
          height: wide ? 78 : 50,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Flex(
              direction: verticalLabels ? Axis.vertical : Axis.horizontal,
              mainAxisSize: MainAxisSize.min,
              children: [
                AnxLineIcon(
                  glyph,
                  size: 22,
                  color: color,
                  strokeWidth: 1.75 + .3 * strength,
                ),
                SizedBox(
                  width: verticalLabels ? 0 : 7,
                  height: verticalLabels ? 4 : 0,
                ),
                Text(
                  label,
                  style: type(
                    wide || !verticalLabels ? 14 : 12,
                    weight: (520 + 160 * strength).round(),
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: s.panel,
        border: Border.all(color: s.line),
        borderRadius: s.corners(32),
        boxShadow: s.ink
            ? null
            : [
                BoxShadow(
                  color: s.text.withValues(alpha: .055),
                  offset: const Offset(0, 5),
                  blurRadius: 20,
                ),
              ],
      ),
      child: AnxTween(current.toDouble(), (t) {
        final buttons = [
          for (var i = 0; i < items.length; i++) destination(i, t),
        ];
        final fraction = 1 / items.length;
        final align = 2 * t / (items.length - 1) - 1;
        return Stack(
          children: [
            Positioned.fill(
              child: FractionallySizedBox(
                alignment: AlignmentDirectional(
                  wide ? 0 : align,
                  wide ? align : 0,
                ),
                widthFactor: wide ? 1 : fraction,
                heightFactor: wide ? fraction : 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: s.accent,
                    borderRadius: s.corners(24, scale: .78),
                  ),
                ),
              ),
            ),
            if (wide)
              Column(mainAxisSize: MainAxisSize.min, children: buttons)
            else
              Row(
                children: [for (final item in buttons) Expanded(child: item)],
              ),
          ],
        );
      }, ms: 385),
    );
  }
}
