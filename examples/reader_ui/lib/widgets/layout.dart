import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'controls.dart';
import 'line_icon.dart';
import 'theme.dart';

class AnxTabs extends StatelessWidget {
  const AnxTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
  }) : assert(selected >= 0 && selected < labels.length);
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        Container(height: 1, color: s.line),
        Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: AnxPress(
                  label: labels[i],
                  selected: selected == i,
                  onTap: () => onChanged(i),
                  child: Container(
                    alignment: Alignment.center,
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
                    child: Text(
                      labels[i],
                      textAlign: TextAlign.center,
                      style: type(
                        14,
                        color: selected == i ? s.accent : s.secondary,
                        weight: selected == i ? 700 : 500,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        IgnorePointer(
          child: AnxTween(
            selected.toDouble(),
            (t) => Align(
              alignment: AlignmentDirectional(
                labels.length == 1 ? 0 : 2 * t / (labels.length - 1) - 1,
                1,
              ),
              child: FractionallySizedBox(
                widthFactor: 1 / labels.length,
                child: Center(
                  child: Container(
                    width: 28,
                    height: 3,
                    decoration: BoxDecoration(
                      color: s.accent,
                      borderRadius: s.corners(4),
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
}

class AnxDisclosure extends StatelessWidget {
  const AnxDisclosure({
    super.key,
    required this.label,
    required this.expanded,
    required this.onChanged,
    required this.child,
  });
  final String label;
  final bool expanded;
  final ValueChanged<bool> onChanged;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final content = expanded ? child : const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: expanded,
          child: AnxPress(
            label: label,
            onTap: () => onChanged(!expanded),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: type(15, color: s.text, weight: 600),
                    ),
                  ),
                  AnxTween(
                    expanded ? 1 : 0,
                    (v) => Transform.rotate(
                      angle: math.pi * v,
                      child: AnxLineIcon(
                        AnxGlyph.down,
                        color: s.secondary,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (s.motion)
          AnimatedSize(
            alignment: Alignment.topCenter,
            duration: const Duration(milliseconds: 235),
            curve: AnxMotion.settle,
            child: content,
          )
        else
          content,
      ],
    );
  }
}

/// The parent supplies a bounded height and owns the preferred width fraction.
class AnxSplitView extends StatelessWidget {
  const AnxSplitView({
    required this.leading,
    required this.trailing,
    required this.label,
    required this.fraction,
    required this.onChanged,
    this.minimum = 90,
    super.key,
  }) : assert(fraction >= 0 && fraction <= 1),
       assert(minimum >= 0);
  final Widget leading, trailing;
  final String label;
  final double fraction, minimum;
  final ValueChanged<double> onChanged;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final sign = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
    return LayoutBuilder(
      builder: (context, c) {
        final handle = math.min(44.0, c.maxWidth);
        final available = c.maxWidth - handle;
        final limit = available <= 0 ? .5 : math.min(.5, minimum / available);
        final current = fraction.clamp(limit, 1 - limit);
        void change(double delta) =>
            onChanged((current + delta).clamp(limit, 1 - limit));
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: available * current,
              child: ClipRect(child: leading),
            ),
            Semantics(
              label: label,
              slider: true,
              value: '${(current * 100).round()}%',
              increasedValue:
                  '${((current + .05).clamp(limit, 1 - limit) * 100).round()}%',
              decreasedValue:
                  '${((current - .05).clamp(limit, 1 - limit) * 100).round()}%',
              onIncrease: () => change(.05),
              onDecrease: () => change(-.05),
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                      change(-.05 * sign),
                  const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                      change(.05 * sign),
                },
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeColumn,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragUpdate: (details) {
                      if (available <= 0) return;
                      final box = context.findRenderObject()! as RenderBox;
                      final x = box.globalToLocal(details.globalPosition).dx;
                      final pos = sign == 1 ? x : c.maxWidth - x;
                      onChanged(
                        ((pos - handle / 2) / available).clamp(
                          limit,
                          1 - limit,
                        ),
                      );
                    },
                    onDoubleTap: () => onChanged(.5),
                    child: Focus(
                      child: Builder(
                        builder: (context) {
                          final focused = Focus.of(context).hasFocus;
                          return SizedBox(
                            width: handle,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(width: 1, color: s.line),
                                Container(
                                  width: focused ? 7 : 4,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: focused ? s.accent : s.secondary,
                                    borderRadius: s.corners(4),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: ClipRect(child: trailing)),
          ],
        );
      },
    );
  }
}

/// Dropping an item on another tile or an external destination uses the same
/// payload. The caller owns the order and the identity of destination folders.
class AnxDropZone<T extends Object> extends StatelessWidget {
  const AnxDropZone({
    super.key,
    required this.onDrop,
    required this.child,
    this.accept,
  });
  final ValueChanged<T> onDrop;
  final bool Function(T)? accept;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return DragTarget<T>(
      onWillAcceptWithDetails: (d) => accept?.call(d.data) ?? true,
      onAcceptWithDetails: (d) => onDrop(d.data),
      builder: (_, items, _) => DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: s.corners(14),
          border: items.isEmpty ? null : Border.all(color: s.accent, width: 3),
        ),
        child: child,
      ),
    );
  }
}

class AnxReorderGrid<T extends Object> extends StatelessWidget {
  const AnxReorderGrid({
    super.key,
    required this.items,
    required this.itemBuilder,
    required this.onChanged,
    this.columns = 2,
    this.spacing = 12,
    this.fullWidth,
    this.feedbackBuilder,
    this.dragAnchorStrategy = childDragAnchorStrategy,
  }) : assert(columns > 0),
       assert(spacing >= 0);
  final List<T> items;
  final Widget Function(BuildContext, T) itemBuilder;
  final ValueChanged<List<T>> onChanged;
  final int columns;
  final double spacing;
  final bool Function(T)? fullWidth;
  final Widget Function(BuildContext, T)? feedbackBuilder;
  final DragAnchorStrategy dragAnchorStrategy;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        Widget tile(T item) {
          final width = fullWidth?.call(item) == true
              ? c.maxWidth
              : math.max(0.0, (c.maxWidth - spacing * (columns - 1)) / columns);
          final child = SizedBox(
            width: width,
            child: itemBuilder(context, item),
          );
          return AnxDropZone<T>(
            key: ValueKey(item),
            accept: (other) => other != item && items.contains(other),
            onDrop: (other) {
              final next = items.toList()..remove(other);
              next.insert(items.indexOf(item), other);
              onChanged(next);
            },
            child: LongPressDraggable<T>(
              data: item,
              maxSimultaneousDrags: 1,
              dragAnchorStrategy: dragAnchorStrategy,
              feedback: InheritedTheme.captureAll(
                context,
                Localizations.override(
                  context: context,
                  child: AnxTheme(
                    display: s.display,
                    motion: false,
                    dark: s.dark,
                    accentColor: s.accentColor,
                    cornerRadius: s.cornerRadius,
                    study: s.study,
                    child: feedbackBuilder == null
                        ? Opacity(opacity: s.ink ? 1 : .92, child: child)
                        : Builder(
                            builder: (context) =>
                                feedbackBuilder!(context, item),
                          ),
                  ),
                ),
              ),
              childWhenDragging: Opacity(
                opacity: s.ink ? 0 : .25,
                child: child,
              ),
              child: child,
            ),
          );
        }

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: items.map(tile).toList(),
        );
      },
    );
  }
}
