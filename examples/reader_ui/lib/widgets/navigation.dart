import 'package:flutter/widgets.dart';
import 'controls.dart';
import 'line_icon.dart';
import 'liquid.dart';
import 'material_surface.dart';
import 'tab_lens.dart';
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
    if (wide) return _buildNavigation(s, null);
    final future = AnxMaterial.of(context) == AnxOptics.refracted
        ? TabLensPrograms.supported
        : null;
    return FutureBuilder<TabLensPrograms?>(
      initialData: TabLensPrograms.ready,
      future: future,
      builder: (_, snapshot) => _buildNavigation(
        s,
        future == null ? null : snapshot.data ?? TabLensPrograms.ready,
      ),
    );
  }

  Widget _buildNavigation(AnxTheme s, TabLensPrograms? programs) {
    final liquid = programs != null;
    final verticalLabels = wide || items.length > 3;
    // The selected label can cross a book cover with the same hue as the
    // accent. Keep some of the foreground contrast through the glass.
    final selectedColor = liquid
        ? Color.lerp(s.accent, s.text, s.dark ? .32 : .24)!
        : s.onAccent;

    Widget content(int index, double strength) {
      final (_, label, glyph) = items[index];
      final color = Color.lerp(
        liquid ? s.text : s.secondary,
        selectedColor,
        strength,
      )!;
      return Container(
        alignment: Alignment.center,
        height: wide ? 78 : 54,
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
      );
    }

    Widget destination(int index, double strength, RRect? cutout) {
      final (id, label, _) = items[index];
      final glyphs = content(index, strength);
      return AnxPress(
        label: label,
        selected: index == current,
        animatePress: wide || !s.liquid,
        onTap: () => onSelect(index),
        radius: 24,
        key: ValueKey('tab-$id'),
        // Only the painted content is clipped. The button keeps its whole
        // hit region, focus node and semantics during refraction.
        child: cutout == null
            ? glyphs
            : ClipPath(
                clipper: TabLensClipper(cutout, inverse: true),
                child: glyphs,
              ),
      );
    }

    if (!wide) {
      return LiquidSelector(
        tabContent: (i) => content(i, 1),
        programs: programs,
        selected: current,
        count: items.length,
        onChanged: onSelect,
        itemBuilder: destination,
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
          for (var i = 0; i < items.length; i++)
            destination(i, (1 - (t - i).abs()).clamp(0.0, 1.0), null),
        ];
        final fraction = 1 / items.length;
        final align = 2 * t / (items.length - 1) - 1;
        return Stack(
          children: [
            Positioned.fill(
              child: FractionallySizedBox(
                alignment: Alignment(0, align),
                widthFactor: 1,
                heightFactor: fraction,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: s.accent,
                    borderRadius: s.corners(24, scale: .78),
                  ),
                ),
              ),
            ),
            Column(mainAxisSize: MainAxisSize.min, children: buttons),
          ],
        );
      }, ms: 385),
    );
  }
}
