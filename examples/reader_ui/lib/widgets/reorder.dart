import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'line_icon.dart';
import 'theme.dart';

/// A small, non-scrolling queue. Only the handle owns the vertical gesture,
/// leaving the body of each row available to a surrounding scroll view.
class AnxReorderList<T extends Object> extends StatefulWidget {
  const AnxReorderList({
    super.key,
    required this.items,
    required this.label,
    required this.itemBuilder,
    required this.onChanged,
    this.extent = 58,
  }) : assert(extent >= 48);

  final List<T> items;
  final String Function(T) label;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final ValueChanged<List<T>> onChanged;
  final double extent;

  @override
  State<AnxReorderList<T>> createState() => _AnxReorderListState<T>();
}

class _AnxReorderListState<T extends Object> extends State<AnxReorderList<T>> {
  T? _held, _focused;
  double _position = 0, _origin = 0;
  int get _to => _position.round();

  @override
  void didUpdateWidget(AnxReorderList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.items.contains(_held)) _held = null;
    if (_held != null) {
      _position = _position.clamp(0.0, widget.items.length - 1.0);
    }
  }

  void _move(T item, int to) {
    final from = widget.items.indexOf(item);
    if (to < 0 || to >= widget.items.length || from == to || from < 0) return;
    final next = widget.items.toList()..removeAt(from);
    next.insert(to, item);
    widget.onChanged(next);
  }

  void _stop({bool cancel = false}) {
    final item = _held;
    setState(() => _held = null);
    if (item != null && !cancel) _move(item, _to);
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final order = widget.items.toList();
    if (_held != null) {
      order.remove(_held);
      order.insert(_to, _held!);
    }
    Widget entry(T item) {
      final i = order.indexOf(item);
      final active = item == _held;
      final label = widget.label(item);
      final row = Row(
        children: [
          const SizedBox(width: 12),
          Expanded(child: widget.itemBuilder(context, item)),
          MouseRegion(
            cursor: active
                ? SystemMouseCursors.grabbing
                : SystemMouseCursors.grab,
            child: Listener(
              // A cancelled pointer can still end a recognized drag.
              onPointerCancel: (_) {
                if (_held == item) _stop(cancel: true);
              },
              child: GestureDetector(
                key: ValueKey(('handle', item)),
                behavior: HitTestBehavior.opaque,
                dragStartBehavior: DragStartBehavior.down,
                onVerticalDragStart: (event) => setState(() {
                  _held = item;
                  _position = i.toDouble();
                  _origin = event.globalPosition.dy - i * widget.extent;
                }),
                onVerticalDragUpdate: (event) {
                  if (_held != item) return;
                  final next =
                      ((event.globalPosition.dy - _origin) / widget.extent)
                          .clamp(0.0, order.length - 1.0);
                  if (s.motion || next.round() != _to) {
                    setState(() => _position = next);
                  }
                },
                onVerticalDragEnd: (_) {
                  if (_held == item) _stop();
                },
                onVerticalDragCancel: () {
                  if (_held == item) _stop(cancel: true);
                },
                child: SizedBox(
                  width: 44,
                  height: widget.extent - 4,
                  child: Center(
                    child: AnxLineIcon(
                      AnxGlyph.handle,
                      size: 22,
                      color: active ? s.accent : s.secondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
      return Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: widget.extent,
        key: ValueKey(item),
        child: AnxTween(
          active ? _position : i.toDouble(),
          (value) => Transform.translate(
            offset: Offset(
              0,
              widget.extent *
                  (active ? (s.motion ? _position : i.toDouble()) : value),
            ),
            child: Semantics(
              label: label,
              value: '${i + 1} / ${order.length}',
              increasedValue: i < order.length - 1
                  ? '${i + 2} / ${order.length}'
                  : null,
              decreasedValue: i > 0 ? '$i / ${order.length}' : null,
              sortKey: OrdinalSortKey(i.toDouble()),
              excludeSemantics: true,
              onDecrease: i > 0 ? () => _move(item, i - 1) : null,
              onIncrease: i < order.length - 1
                  ? () => _move(item, i + 1)
                  : null,
              child: FocusableActionDetector(
                onShowFocusHighlight: (focus) => setState(() {
                  if (focus) _focused = item;
                  if (!focus && _focused == item) _focused = null;
                }),
                shortcuts: const {
                  SingleActivator(LogicalKeyboardKey.arrowUp): _Move(-1),
                  SingleActivator(LogicalKeyboardKey.arrowDown): _Move(1),
                },
                actions: {
                  _Move: CallbackAction<_Move>(
                    onInvoke: (action) {
                      if (_held == null) _move(item, i + action.delta);
                      return null;
                    },
                  ),
                },
                child: AnxTween(
                  active ? 1 : 0,
                  (t) => Transform.scale(
                    scale: s.motion ? 1 + .025 * t : 1,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      decoration: BoxDecoration(
                        color: Color.lerp(s.panel, s.tint(.06), t),
                        border: Border.all(
                          color: _focused == item || active ? s.accent : s.line,
                          width: _focused == item || active ? 2 : 1,
                        ),
                        borderRadius: s.corners(16),
                        boxShadow: s.ink || t == 0
                            ? null
                            : [
                                BoxShadow(
                                  color: const Color(
                                    0xff05132b,
                                  ).withValues(alpha: .17 * t),
                                  blurRadius: 18 * t,
                                  offset: Offset(0, 5 * t),
                                ),
                              ],
                      ),
                      child: row,
                    ),
                  ),
                ),
              ),
            ),
          ),
          ms: active ? 0 : 275,
        ),
      );
    }

    return SizedBox(
      height: widget.extent * order.length,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final item in order)
            if (item != _held) entry(item),
          if (_held != null) entry(_held!),
        ],
      ),
    );
  }
}

class _Move extends Intent {
  const _Move(this.delta);
  final int delta;
}
