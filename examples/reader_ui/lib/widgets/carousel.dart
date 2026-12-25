import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'theme.dart';

/// A controlled pager for short collections. The indicator follows the same
/// scroll position as the cards, including when a fling is interrupted.
class AnxCarousel extends StatefulWidget {
  const AnxCarousel({
    super.key,
    required this.count,
    required this.index,
    required this.label,
    required this.itemBuilder,
    required this.onChanged,
    this.fraction = .47,
  }) : assert(count > 0 && index >= 0 && index < count),
       assert(fraction > 0 && fraction <= 1);

  final int count, index;
  final double fraction;
  final String label;
  final IndexedWidgetBuilder itemBuilder;
  final ValueChanged<int> onChanged;

  @override
  State<AnxCarousel> createState() => _AnxCarouselState();
}

class _AnxCarouselState extends State<AnxCarousel> {
  late PageController _controller = _create();
  int? _target;
  double _drag = 0;
  bool _motion = false;
  final _focus = FocusNode();

  PageController _create() => PageController(
    initialPage: widget.index,
    keepPage: false,
    viewportFraction: widget.fraction,
  );

  double get _page =>
      _controller.hasClients && _controller.position.hasContentDimensions
      ? _controller.page ?? widget.index.toDouble()
      : widget.index.toDouble();

  @override
  void didUpdateWidget(AnxCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fraction != widget.fraction) {
      _controller.dispose();
      _controller = _create();
      _target = null;
    } else if (oldWidget.index != widget.index &&
        (_target != null || _page.round() != widget.index)) {
      _moveTo(widget.index);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = AnxTheme.of(context).motion;
    if (_motion && !motion && _controller.hasClients) {
      _target = null;
      _controller.jumpToPage(widget.index);
    }
    _motion = motion;
  }

  void _moveTo(int index) {
    if (!_controller.hasClients) return;
    if (!_motion) {
      _controller.jumpToPage(index);
      return;
    }
    _target = index;
    _controller
        .animateToPage(
          index,
          duration: AnxMotion.enter,
          curve: AnxMotion.settle,
        )
        .whenComplete(() {
          if (mounted && _target == index) _target = null;
        });
  }

  void _select(int index) {
    if (index < 0 || index >= widget.count || index == widget.index) return;
    widget.onChanged(index);
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final direction = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    final behavior = ScrollConfiguration.of(context);
    return Semantics(
      label: widget.label,
      value: '${widget.index + 1} / ${widget.count}',
      increasedValue: widget.index < widget.count - 1
          ? '${widget.index + 2} / ${widget.count}'
          : null,
      decreasedValue: widget.index > 0
          ? '${widget.index} / ${widget.count}'
          : null,
      excludeSemantics: true,
      onIncrease: widget.index < widget.count - 1
          ? () => _select(widget.index + 1)
          : null,
      onDecrease: widget.index > 0 ? () => _select(widget.index - 1) : null,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              _select(widget.index - direction),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _select(widget.index + direction),
          const SingleActivator(LogicalKeyboardKey.home): () => _select(0),
          const SingleActivator(LogicalKeyboardKey.end): () =>
              _select(widget.count - 1),
        },
        child: Focus(
          focusNode: _focus,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => _focus.requestFocus(),
            onHorizontalDragStart: s.motion ? null : (_) => _drag = 0,
            onHorizontalDragUpdate: s.motion
                ? null
                : (e) => _drag += e.delta.dx,
            onHorizontalDragEnd: s.motion
                ? null
                : (e) {
                    final v = e.primaryVelocity ?? 0;
                    if (_drag.abs() > 20 || v.abs() > 250) {
                      _select(
                        widget.index -
                            direction *
                                (v.abs() > 250 ? v : _drag).sign.toInt(),
                      );
                    }
                  },
            child: Column(
              children: [
                Expanded(
                  child: NotificationListener<ScrollStartNotification>(
                    onNotification: (event) {
                      if (event.dragDetails != null) _target = null;
                      return false;
                    },
                    child: ScrollConfiguration(
                      behavior: behavior.copyWith(
                        overscroll: false,
                        scrollbars: false,
                        dragDevices: {
                          ...behavior.dragDevices,
                          PointerDeviceKind.mouse,
                        },
                      ),
                      child: PageView.builder(
                        controller: _controller,
                        itemCount: widget.count,
                        physics: s.motion
                            ? const ClampingScrollPhysics()
                            : const NeverScrollableScrollPhysics(),
                        onPageChanged: (i) {
                          if (_target == null && s.motion) _select(i);
                        },
                        itemBuilder: (context, i) => GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _select(i),
                          child: ListenableBuilder(
                            listenable: _controller,
                            child: RepaintBoundary(
                              child: widget.itemBuilder(context, i),
                            ),
                            builder: (_, child) {
                              final distance = (_page - i).abs().clamp(
                                0.0,
                                1.0,
                              );
                              return Transform.scale(
                                scale: 1 - .21 * distance,
                                child: Opacity(
                                  opacity: s.ink ? 1 : 1 - .48 * distance,
                                  child: child,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 22,
                  child: ListenableBuilder(
                    listenable: _controller,
                    builder: (_, _) => FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < widget.count; i++)
                            _dot(s, math.max(0, 1 - (_page - i).abs())),
                        ],
                      ),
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

  Widget _dot(AnxTheme s, double weight) => Container(
    width: 5 + 13 * weight,
    height: 5,
    margin: const EdgeInsets.symmetric(horizontal: 3),
    decoration: BoxDecoration(
      color: Color.lerp(s.track, s.accent, weight),
      borderRadius: BorderRadius.circular(4),
    ),
  );
}
