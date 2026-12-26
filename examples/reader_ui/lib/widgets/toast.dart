import 'dart:async';

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/widgets.dart';
import '../l10n/generated/strings.dart';
import 'controls.dart';
import 'line_icon.dart';
import 'theme.dart';

/// Local to a route. Nothing outlives the sample data captured by actions.
class AnxToaster extends StatefulWidget {
  const AnxToaster({
    required this.child,
    this.bottom = 16,
    this.dismissLabel,
    this.expandLabel,
    this.foldLabel,
    super.key,
  });
  final String? dismissLabel, expandLabel, foldLabel;
  final Widget child;
  final double bottom;
  static AnxToasterState of(BuildContext context) =>
      context.findAncestorStateOfType<AnxToasterState>()!;

  @override
  AnxToasterState createState() => AnxToasterState();
}

class _Message {
  _Message(
    this.text,
    this.icon,
    this.undo,
    this.id,
    this.leading,
    this.duration,
  );
  final String text;
  final AnxGlyph icon;
  final VoidCallback? undo;
  final Object? id;
  final Widget? leading;
  final Duration duration;
  bool leaving = false;
}

class AnxToasterState extends State<AnxToaster> {
  final List<_Message> _stack = [];
  Timer? _timer;
  double? _drag;

  void _endDrag({double velocity = 0, bool cancel = false}) {
    final spread = _drag;
    if (spread == null) return;
    setState(() {
      _drag = null;
      if (!cancel && _active.length > 1) {
        _open = velocity.abs() > 350 ? velocity < 0 : spread >= .5;
      }
    });
    _restart();
  }

  bool _open = false, _pressed = false, _hover = false;
  bool _accessible = false, _motion = false;
  Iterable<_Message> get _active => _stack.where((m) => !m.leaving);

  void clear() {
    _timer?.cancel();
    setState(() {
      _stack.clear();
      _drag = null;
      _open = _hover = _pressed = false;
    });
  }

  void show(
    String text, {
    AnxGlyph icon = AnxGlyph.check,
    VoidCallback? undo,
    Object? id,
    Widget? leading,
    Duration duration = const Duration(seconds: 5),
  }) {
    setState(() {
      if (id != null) _stack.removeWhere((m) => m.id == id);
      _stack.insert(0, _Message(text, icon, undo, id, leading, duration));
      if (_stack.length > 3) _stack.removeLast();
    });
    _restart();
  }

  // Only the front card ages. Hidden actions get a full reading interval.
  void _restart() {
    _timer?.cancel();
    if (_active.isEmpty || _pressed || _hover || _accessible || _open) return;
    _timer = Timer(_active.first.duration, () => _dismiss(_active.first));
  }

  void _dismiss(_Message m, {bool swiped = false}) {
    setState(() {
      if (_motion && !swiped) {
        m.leaving = true;
      } else {
        _stack.remove(m);
      }
      if (_active.length < 2) {
        _open = false;
        _drag = null;
      }
      _hover = _pressed = false;
    });
    _restart();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _accessible = MediaQuery.accessibleNavigationOf(context);
    _motion = AnxTheme.of(context).motion;
    if (!_motion) _stack.removeWhere((m) => m.leaving);
    _restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final height =
        MediaQuery.textScalerOf(context).scale(14).clamp(14.0, 30.0) + 46.0;
    final active = _active.toList();
    final spreadTarget = _open ? 1.0 : 0.0;
    final dragging = _motion && _drag != null;
    Widget card(_Message m) {
      final index = active.indexOf(m);
      final behind = index > 0 && !_open;
      final canExpand = index == 0 && active.length > 1;
      final toggle = _open
          ? widget.foldLabel ?? Strings.of(context).foldMessages
          : widget.expandLabel ?? Strings.of(context).expandMessages;
      final message = Row(
        children: [
          const SizedBox(width: 14),
          DecoratedBox(
            decoration: BoxDecoration(shape: BoxShape.circle, color: s.accent),
            child: SizedBox.square(
              dimension: 26,
              child:
                  m.leading ??
                  AnxLineIcon(
                    m.icon,
                    color: s.onAccent,
                    size: 16,
                    strokeWidth: 2.2,
                  ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              m.text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: type(14, color: s.text, weight: 610),
            ),
          ),
          if (canExpand)
            AnxLineIcon(
              _open ? AnxGlyph.down : AnxGlyph.up,
              size: 16,
              color: s.secondary,
            ),
        ],
      );
      final contents = Container(
        height: height,
        decoration: BoxDecoration(
          color: s.panel,
          border: Border.all(color: s.line, width: s.ink ? 1.5 : 1),
          borderRadius: s.corners(21, scale: .9),
          boxShadow: s.ink
              ? null
              : [
                  BoxShadow(
                    color: s.text.withValues(alpha: s.dark ? .055 : .12),
                    blurRadius: 20,
                    offset: const Offset(0, 5),
                  ),
                ],
        ),
        child: Row(
          children: [
            Expanded(
              child: canExpand
                  ? AnxPress(
                      label: '${m.text} · $toggle',
                      onTap: () {
                        setState(() => _open = !_open);
                        _restart();
                      },
                      child: SizedBox.expand(child: message),
                    )
                  : message,
            ),
            if (m.undo != null)
              AnxPress(
                label: Strings.of(context).undo,
                onTap: () {
                  _dismiss(m);
                  m.undo!();
                },
                child: Container(
                  alignment: Alignment.center,
                  constraints: const BoxConstraints(
                    minHeight: 44,
                    minWidth: 48,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  child: Text(
                    Strings.of(context).undo,
                    style: type(14, weight: 700, color: s.accent),
                  ),
                ),
              ),
            AnxPress(
              label: widget.dismissLabel ?? Strings.of(context).dismissMessage,
              onTap: () => _dismiss(m),
              child: SizedBox.square(
                dimension: 44,
                child: AnxLineIcon(
                  AnxGlyph.close,
                  size: 17,
                  color: s.secondary,
                ),
              ),
            ),
          ],
        ),
      );
      final swipe = Dismissible(
        key: ObjectKey(m),
        direction: DismissDirection.horizontal,
        resizeDuration: null,
        movementDuration: _motion
            ? AnxMotion.exit
            : const Duration(milliseconds: 1),
        dismissThresholds: const {DismissDirection.horizontal: .25},
        onDismissed: (_) => _dismiss(m, swiped: true),
        child: contents,
      );
      final pose = _motion
          ? TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: m.leaving ? 0 : 1),
              duration: m.leaving ? AnxMotion.exit : AnxMotion.enter,
              curve: AnxMotion.settle,
              onEnd: () {
                if (m.leaving) setState(() => _stack.remove(m));
              },
              child: swipe,
              builder: (_, t, child) => Opacity(
                opacity: t,
                child: Transform.translate(
                  offset: Offset(0, (1 - t) * 30),
                  child: Transform.scale(scale: .95 + .05 * t, child: child),
                ),
              ),
            )
          : swipe;
      return Align(
        key: ObjectKey(m),
        alignment: Alignment.bottomCenter,
        child: AnxTween(
          (index < 0 ? _stack.indexOf(m) : index).toDouble(),
          (depth) => AnxTween(
            dragging ? _drag! : spreadTarget,
            (spread) => Padding(
              padding: EdgeInsets.only(
                bottom: depth * (10 + (height - 1) * spread),
              ),
              child: Transform.scale(
                alignment: Alignment.topCenter,
                scale: 1 - depth * .047 * (1 - spread),
                child: IgnorePointer(
                  ignoring: behind || m.leaving,
                  child: ExcludeFocus(
                    excluding: behind || m.leaving,
                    child: ExcludeSemantics(
                      excluding: behind || m.leaving,
                      child: Semantics(liveRegion: !behind, child: pose),
                    ),
                  ),
                ),
              ),
            ),
            ms: dragging ? 0 : 365,
          ),
          ms: 365,
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_stack.isNotEmpty)
          Positioned.fill(
            bottom: widget.bottom,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 464),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: MouseRegion(
                    opaque: false,
                    hitTestBehavior: HitTestBehavior.deferToChild,
                    onEnter: (_) {
                      _hover = true;
                      _restart();
                    },
                    onExit: (_) {
                      _hover = false;
                      _restart();
                    },
                    child: Listener(
                      onPointerDown: (_) {
                        _pressed = true;
                        _restart();
                      },
                      onPointerUp: (_) {
                        _pressed = false;
                        _restart();
                      },
                      onPointerCancel: (_) {
                        _pressed = false;
                        _endDrag(cancel: true);
                        _restart();
                      },
                      child: GestureDetector(
                        dragStartBehavior: DragStartBehavior.down,
                        onVerticalDragStart: active.length < 2
                            ? null
                            : (_) {
                                _drag = spreadTarget;
                              },
                        onVerticalDragUpdate: active.length < 2
                            ? null
                            : (event) {
                                if (_drag == null) return;
                                _drag =
                                    (_drag! -
                                            event.delta.dy /
                                                (height * (active.length - 1)))
                                        .clamp(0.0, 1.0);
                                if (_motion) setState(() {});
                              },
                        onVerticalDragEnd: active.length < 2
                            ? null
                            : (event) => _endDrag(
                                velocity: event.primaryVelocity ?? 0,
                              ),
                        onVerticalDragCancel: () => _endDrag(cancel: true),
                        child: Stack(
                          fit: StackFit.expand,
                          clipBehavior: Clip.none,
                          children: [for (final m in _stack.reversed) card(m)],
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
}
