import 'package:flutter/gestures.dart'
    show DragStartBehavior, DeviceGestureSettings;
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'line_icon.dart';
import 'number.dart';

import 'theme.dart';
import 'lens.dart';
import 'liquid.dart';
import 'material_surface.dart';

/// One activation path for keyboard, touch, mouse and assistive technology.
class AnxPress extends StatefulWidget {
  const AnxPress({
    required this.label,
    required this.onTap,
    required this.child,
    this.toggled,
    this.selected,
    this.radius = 12,
    this.animatePress = true,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final Widget child;
  final bool? toggled;
  final bool? selected;
  final double radius;
  final bool animatePress;

  @override
  State<AnxPress> createState() => _AnxPressState();
}

class _AnxPressState extends State<AnxPress>
    with SingleTickerProviderStateMixin {
  bool down = false, hover = false, focus = false;
  Offset point = Offset.zero;
  AnimationController? _pressure;

  void _press() {
    if (_pressure == null) {
      setState(() => _pressure = AnimationController.unbounded(vsync: this));
    }
    down = true;
    _pressure!.animateTo(
      1,
      duration: const Duration(milliseconds: 82),
      curve: Curves.easeOutCubic,
    );
  }

  void _release({bool cancel = false}) {
    if (!down) return;
    down = false;
    final controller = _pressure!;
    // A quick tap can begin and end between two vsyncs. Keep that tap visible,
    // but never synthesize a pulse if the enclosing scroll view won the drag.
    final start = cancel ? controller.value : controller.value.clamp(.58, 1.0);
    controller.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 560, damping: 34),
        start,
        0,
        0,
        snapToEnd: true,
        tolerance: const Tolerance(distance: .001, velocity: .04),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AnxMaterial.motion(context)) {
      down = false;
      _pressure?.value = 0;
    }
  }

  @override
  void dispose() {
    _pressure?.dispose();
    super.dispose();
  }

  void light(PointerEvent event) {
    final size = context.size!;
    setState(
      () => point = Offset(
        (event.localPosition.dx / size.width * 2 - 1).clamp(-1, 1),
        (event.localPosition.dy / size.height * 2 - 1).clamp(-1, 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = AnxTheme.of(context);
    final enabled = widget.onTap != null;
    final animate =
        AnxMaterial.motion(context) && widget.animatePress && enabled;
    return Semantics(
      label: widget.label,
      enabled: enabled,
      selected: widget.selected,
      toggled: widget.toggled,
      button: widget.toggled == null,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (v) => setState(() => focus = v),
        onShowHoverHighlight: (v) => setState(() => hover = v),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (animate) {
                _press();
                _release();
              }
              widget.onTap?.call();
              return null;
            },
          ),
        },
        child: Listener(
          onPointerDown: animate
              ? (e) {
                  if (style.liquid) light(e);
                  _press();
                }
              : null,
          onPointerMove: animate && style.liquid
              ? (e) {
                  if (down) light(e);
                }
              : null,
          onPointerUp: (_) => _release(),
          onPointerCancel: (_) => _release(cancel: true),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onTapCancel: () => _release(cancel: true),
            child: AnimatedBuilder(
              animation: _pressure ?? const AlwaysStoppedAnimation(0.0),
              builder: (context, _) {
                final t = animate ? _pressure?.value ?? 0.0 : 0.0;
                return Transform.scale(
                  scale: 1 - t * (style.liquid ? .051 : .036),
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      color: hover && enabled && !style.ink
                          ? style.accent.withValues(alpha: .055)
                          : null,
                      borderRadius: style.corners(widget.radius),
                      border: focus
                          ? Border.all(color: style.accent, width: 2)
                          : null,
                    ),
                    child: LensTouch(t.clamp(0, 1), point, child: widget.child),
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

enum AnxButtonStyle { filled, secondary, icon }

class AnxButton extends StatelessWidget {
  const AnxButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.glyph,
    this.style = AnxButtonStyle.filled,
    this.selected,
    super.key,
  }) : assert(icon == null || glyph == null),
       assert(style != AnxButtonStyle.icon || icon != null || glyph != null);

  final String label;
  final IconData? icon;
  final AnxGlyph? glyph;
  final VoidCallback? onTap;
  final AnxButtonStyle style;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final round = style == AnxButtonStyle.icon;
    final filled =
        style == AnxButtonStyle.filled ||
        (selected == true && (s.study == null || round));
    final fg = filled
        ? s.onAccent
        : selected == true
        ? s.accent
        : s.text;
    return AnxPress(
      label: label,
      selected: selected,
      onTap: onTap,
      radius: 30,
      child: AnxSurface(
        finish: filled ? Finish.primary : Finish.neutral,
        child: SizedBox(
          width: round ? 46 : null,
          height: 46,
          child: Center(
            widthFactor: 1,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: round ? 0 : 18),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: AnxSwap(
                  value: (label, glyph, icon, selected),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (glyph != null)
                        AnxLineIcon(glyph!, size: round ? 23 : 20, color: fg)
                      else if (icon != null)
                        Icon(icon, size: round ? 20 : 18, color: fg),
                      if (!round) ...[
                        if (icon != null || glyph != null)
                          const SizedBox(width: 8),
                        Text(label, style: type(15, weight: 600, color: fg)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A compact, shadow-free option for horizontal lists and quick actions.
class AnxChip extends StatelessWidget {
  const AnxChip({
    required this.label,
    required this.onTap,
    this.selected,
    super.key,
  });
  final String label;
  final bool? selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final active = selected == true;
    final ink = active ? s.onAccent : s.text;
    return AnxPress(
      label: label,
      onTap: onTap,
      selected: selected,
      radius: 24,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: active
              ? s.accent
              : s.liquid
              ? s.panel.withValues(alpha: .54)
              : s.wash,
          borderRadius: s.corners(24),
          border: Border.all(color: active ? s.accent : s.line),
        ),
        child: Center(
          widthFactor: 1,
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: type(14, color: ink, weight: active ? 650 : 530),
          ),
        ),
      ),
    );
  }
}

class AnxSwitch extends StatelessWidget {
  const AnxSwitch({
    required this.label,
    required this.value,
    required this.onChanged,
    this.compact = false,
    super.key,
  });
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return AnxPress(
      label: label,
      toggled: value,
      animatePress: !s.liquid || s.study != null,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      radius: 23,
      child: SizedBox(
        height: 46,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!compact) ...[
              Text(
                label,
                style: type(
                  14,
                  weight: 550,
                  color: onChanged == null ? s.secondary : s.text,
                ),
              ),
              const SizedBox(width: 11),
            ],
            _SwitchTrack(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _SwitchTrack extends StatefulWidget {
  const _SwitchTrack({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  State<_SwitchTrack> createState() => _SwitchTrackState();
}

class _SwitchTrackState extends State<_SwitchTrack> {
  static const travel = 53 - 28 - 6.6;
  double? drag;
  bool pressed = false;

  void cancel() {
    if (drag == null && !pressed) return;
    setState(() {
      drag = null;
      pressed = false;
    });
  }

  @override
  void didUpdateWidget(_SwitchTrack old) {
    super.didUpdateWidget(old);
    if (widget.onChanged == null) {
      drag = null;
      pressed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final value = widget.value;
    final enabled = widget.onChanged != null;
    final direction = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    final resting = value ? 1.0 : 0.0;
    final liquid = s.liquid && s.study == null;
    final track = Listener(
      onPointerCancel: (_) => cancel(),
      child: GestureDetector(
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragDown: enabled && liquid
            ? (_) => setState(() => pressed = true)
            : null,
        onHorizontalDragStart: !enabled ? null : (_) => drag = resting,
        onHorizontalDragUpdate: !enabled
            ? null
            : (e) {
                if (drag == null) return;
                drag = (drag! + direction * e.delta.dx / (liquid ? travel : 22))
                    .clamp(0, 1);
                if (liquid || s.motion) setState(() {});
              },
        onHorizontalDragCancel: cancel,
        onHorizontalDragEnd: !enabled
            ? null
            : (e) {
                if (drag == null) return;
                final velocity = direction * (e.primaryVelocity ?? 0);
                final next = velocity.abs() >= 380
                    ? velocity > 0
                    : (drag ?? resting) >= .5;
                cancel();
                if (next != value) widget.onChanged!(next);
              },
        child: liquid
            ? liquidTrack(s, resting, direction)
            : regularTrack(s, resting),
      ),
    );
    if (!liquid) return track;
    // The thumb travels only 18.4 logical pixels. The default touch slop
    // would consume nearly the entire drag before showing any movement.
    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(gestureSettings: const DeviceGestureSettings(touchSlop: 6)),
      child: track,
    );
  }

  Widget liquidTrack(AnxTheme s, double resting, int direction) => LiquidMotion(
    position: drag ?? resting,
    unitWidth: travel,
    pressed: pressed,
    tracking: drag != null,
    builder: (motion) {
      final value = motion.position;
      final lift = motion.lift;
      final stretch = motion.stretch;
      final t = value.clamp(0.0, 1.0);
      final width = 28 * (1 + .42 * lift + stretch);
      final height = 24.4 * (1 + .40 * lift - .3 * stretch);
      return SizedBox(
        width: 53,
        height: 31,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color.lerp(
                    s.dark ? s.track : const Color(0x43212f59),
                    s.accent,
                    t,
                  ),
                  borderRadius: s.corners(22, scale: .8),
                ),
              ),
            ),
            PositionedDirectional(
              start: 17.3 + value * travel - width / 2,
              top: (31 - height) / 2,
              width: width,
              height: height,
              child: LiquidLens(
                radius: s.corners(20, scale: .68),
                base: const Color(0xffffffff),
                lift: lift,
                light: direction * (2 * t - 1),
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget regularTrack(AnxTheme s, double resting) {
    final compact = s.study != null;
    final enabled = widget.onChanged != null;
    final value = widget.value;
    return AnxTween(
      s.motion && enabled ? drag ?? resting : resting,
      (t) => Container(
        width: compact ? 44 : 53,
        height: compact ? 25 : 31,
        padding: const EdgeInsets.all(3.3),
        alignment: AlignmentDirectional(2 * t - 1, 0),
        decoration: BoxDecoration(
          color: Color.lerp(
            s.ink
                ? s.panel
                : s.liquid
                ? const Color(0x43212f59)
                : s.track,
            s.accent,
            t,
          ),
          borderRadius: compact
              ? BorderRadius.circular(16)
              : s.corners(22, scale: .8),
          border: s.ink ? Border.all(color: s.text, width: 1.4) : null,
        ),
        child: SizedBox(
          width: (compact ? 18.4 : 28) + (s.liquid ? 26 : 12) * t * (1 - t),
          height: compact ? 18.4 : 24.4,
          child: s.liquid
              ? const AnxSurface(
                  finish: Finish.handle,
                  child: SizedBox.expand(),
                )
              : DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: compact
                        ? BorderRadius.circular(12)
                        : s.corners(18, scale: .63),
                    color: s.ink && !value ? s.text : const Color(0xffffffff),
                    boxShadow: s.ink
                        ? null
                        : const [
                            BoxShadow(
                              color: Color(0x27344862),
                              blurRadius: 3,
                              offset: Offset(0, 1),
                            ),
                          ],
                  ),
                ),
        ),
      ),

      ms: drag == null ? 270 : 0,
    );
  }
}

typedef AnxOption = ({String label, Widget child});

class AnxSegments extends StatelessWidget {
  const AnxSegments({
    required this.options,
    required this.selected,
    required this.onChanged,
    super.key,
  }) : assert(options.length > 1);
  final List<AnxOption> options;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final liquid = s.liquid && s.study == null;
    final flat = s.paper || s.airy;
    Widget item(int i, double strength) {
      final option = options[i];
      final color = liquid
          ? Color.lerp(s.text, s.accent, strength)!
          : i != selected
          ? (s.liquid ? s.text : s.secondary)
          : (s.ink && !s.paper ? s.panel : s.accent);
      return AnxPress(
        label: option.label,
        selected: selected == i,
        animatePress: !liquid,
        onTap: () => onChanged(i),
        radius: 24,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: IconTheme(
              data: IconThemeData(color: color, size: 19),
              child: DefaultTextStyle(
                style: type(14, color: color, weight: flat ? 610 : 500),
                child: option.child,
              ),
            ),
          ),
        ),
      );
    }

    if (liquid) {
      return LiquidSelector(
        selected: selected,
        count: options.length,
        onChanged: onChanged,
        itemBuilder: (i, strength, _) => item(i, strength),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final rtl = Directionality.of(context) == TextDirection.rtl;
        void dragTo(Offset point) {
          final inset = s.paper || s.airy ? 0.0 : 4.0;
          final width = constraints.maxWidth - inset * 2;
          if (!width.isFinite || width <= 0) return;
          final fraction = ((point.dx - inset) / width).clamp(0.0, 1.0);
          final next = ((rtl ? 1 - fraction : fraction) * options.length)
              .floor()
              .clamp(0, options.length - 1);
          if (next != selected) onChanged(next);
        }

        final indicator = flat
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: s.airy ? (s.ink ? s.accent : s.tint(.09)) : null,
                  borderRadius: s.airy ? s.corners(10) : null,
                  border: s.paper
                      ? Border(bottom: BorderSide(width: 2, color: s.accent))
                      : null,
                ),
              )
            : AnxSurface(
                finish: s.ink ? Finish.primary : Finish.handle,
                child: const SizedBox.expand(),
              );
        final content = Stack(
          fit: StackFit.expand,
          children: [
            AnxTween(selected.toDouble(), (t) {
              final phase = t - t.floor();
              return FractionallySizedBox(
                alignment: AlignmentDirectional(
                  2 * t / (options.length - 1) - 1,
                  0,
                ),
                widthFactor:
                    (1 + (s.liquid ? .7 : .22) * phase * (1 - phase)) /
                    options.length,
                child: indicator,
              );
            }, ms: 265),
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < options.length; i++)
                  Expanded(child: item(i, i == selected ? 1 : 0)),
              ],
            ),
          ],
        );
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (event) => dragTo(event.localPosition),
          onHorizontalDragUpdate: (event) => dragTo(event.localPosition),
          child: SizedBox(
            height: 48,
            child: flat
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      border: s.paper
                          ? Border(bottom: BorderSide(color: s.line))
                          : null,
                    ),
                    child: content,
                  )
                : AnxSurface(
                    finish: Finish.inset,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: content,
                    ),
                  ),
          ),
        );
      },
    );
  }
}

class AnxStepper extends StatelessWidget {
  const AnxStepper({
    required this.value,
    required this.decrease,
    required this.increase,
    required this.onDecrease,
    required this.onIncrease,
    super.key,
  });
  final String value, decrease, increase;
  final VoidCallback? onDecrease, onIncrease;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    Widget button(String label, AnxGlyph icon, VoidCallback? action) =>
        AnxPress(
          label: label,
          onTap: action,
          radius: 24,
          child: SizedBox(
            width: 48,
            height: 46,
            child: AnxLineIcon(
              icon,
              size: 18,
              color: action == null && !s.ink
                  ? s.secondary.withValues(alpha: .4)
                  : s.text,
            ),
          ),
        );
    Widget line() => Container(
      width: 1,
      height: 15,
      color: s.ink ? s.text : s.text.withValues(alpha: .14),
    );
    return AnxSurface(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(decrease, AnxGlyph.remove, onDecrease),
          line(),
          SizedBox(
            width: 54,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: switch (int.tryParse(value)) {
                final int n when n >= 0 && '$n' == value => AnxNumber(
                  n,
                  style: type(16, weight: 600, color: s.text),
                ),
                _ => Text(value, style: type(16, weight: 600, color: s.text)),
              },
            ),
          ),
          line(),
          button(increase, AnxGlyph.add, onIncrease),
        ],
      ),
    );
  }
}

/// Short, interruptible replacement for a changed label or glyph. The outgoing
/// face is excluded from semantics while the new value comes into view.
class AnxSwap extends StatelessWidget {
  const AnxSwap({required this.value, required this.child, super.key});
  final Object value;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!AnxMaterial.motion(context)) return child;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 245),
      reverseDuration: const Duration(milliseconds: 125),
      switchInCurve: AnxMotion.settle,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: _transition,
      layoutBuilder: (current, old) => Stack(
        alignment: Alignment.center,
        children: [
          for (final entry in old)
            ExcludeSemantics(child: IgnorePointer(child: entry)),
          if (current != null) current,
        ],
      ),
      child: KeyedSubtree(key: ValueKey(value), child: child),
    );
  }

  static Widget _transition(Widget child, Animation<double> animation) =>
      AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (_, child) {
          final t = animation.value;
          final leaving = animation.status == AnimationStatus.reverse;
          return Opacity(
            opacity: t,
            child: FractionalTranslation(
              translation: Offset(0, (leaving ? -.22 : .28) * (1 - t)),
              child: Transform.scale(scale: .93 + .07 * t, child: child),
            ),
          );
        },
      );
}
