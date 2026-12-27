import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import '../src/third_party/liquid_glass_widgets/indicator_jelly.dart';
import 'theme.dart';

/// Positions use the host's units (slots or fractions). Negative stretch
/// gathers the sides of the lens and displaces volume vertically.
typedef LensFrame = ({
  double position,
  double lift,
  double stretch,
  double pressure,
  double sway,
  IndicatorJelly jelly,
});

class LiquidMotion extends StatefulWidget {
  const LiquidMotion({
    super.key,
    required this.position,
    required this.unitWidth,
    required this.pressed,
    required this.tracking,
    required this.builder,
    this.itemCount,
    this.dragOffset = 0,
    this.pulseOnChange = true,
  });

  final double position, unitWidth;
  final bool pressed, tracking, pulseOnChange;
  final int? itemCount;
  final double dragOffset;
  bool get selector => itemCount != null;
  final Widget Function(LensFrame frame) builder;

  @override
  State<LiquidMotion> createState() => _LiquidMotionState();
}

/// One clock drives both sides of the lens. Retargeting a moving spring
/// preserves its velocity, including when another tap interrupts a landing.
class _Spring {
  _Spring(this.value) : target = value;

  double value, target;
  double velocity = 0;
  double elapsed = 0;
  SpringSimulation? simulation;

  void snap(double next) {
    value = target = next;
    velocity = 0;
    simulation = null;
  }

  void move(double next, int ms, double bounce, {double impulse = 0}) {
    target = next;
    elapsed = 0;
    simulation = SpringSimulation(
      SpringDescription.withDurationAndBounce(
        duration: Duration(milliseconds: ms),
        bounce: bounce,
      ),
      value,
      target,
      velocity + impulse,
      tolerance: const Tolerance(distance: .0005, velocity: .006),
    );
  }

  void advance(double dt) {
    final current = simulation;
    if (current == null) return;
    elapsed += dt;
    if (current.isDone(elapsed)) {
      snap(target);
    } else {
      value = current.x(elapsed);
      velocity = current.dx(elapsed);
    }
  }
}

class _LiquidMotionState extends State<LiquidMotion>
    with SingleTickerProviderStateMixin {
  late final _ticker = createTicker(_tick);
  late final _lead = _Spring(widget.position);
  late final _tail = _Spring(widget.position);
  final _lift = _Spring(0);
  final _pressure = _Spring(0);
  final _squeeze = _Spring(0);
  final _sway = _Spring(0);
  late final _springs = [_lead, _tail, _lift, _pressure, _squeeze, _sway];

  bool _animate = false;
  bool _glass = false;
  Duration _lastTick = Duration.zero;
  double _raisedFor = 0;
  double _heading = 0;
  double? _turn;
  double _speed = 0, _cruise = 0;
  double _dragDistance = 0;

  void _reset() {
    _ticker.stop();
    _lead.snap(widget.position);
    _tail.snap(widget.position);
    _lift.snap(0);
    _pressure.snap(0);
    _squeeze.snap(0);
    _sway.snap(0);
    _turn = null;
    _dragDistance = _heading = _speed = _cruise = _raisedFor = 0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate =
        AnxTheme.of(context).motion && !MediaQuery.disableAnimationsOf(context);
    final glass = AnxTheme.of(context).liquid;
    if (!_animate || _glass != glass) _reset();
    _glass = glass;
  }

  @override
  void didUpdateWidget(LiquidMotion old) {
    super.didUpdateWidget(old);
    if (!_animate || widget.itemCount != old.itemCount) {
      _reset();
      return;
    }
    final moved = widget.position != old.position;
    final released = old.tracking && !widget.tracking;
    final down = widget.pressed && !old.pressed;
    final up = !widget.pressed && old.pressed;
    // A short tap may begin and end between two frames.
    final tap =
        moved && !widget.pressed && !old.pressed && widget.pulseOnChange;
    if (_glass && (down || tap)) {
      _raisedFor = 0;
      _lift.move(1, widget.selector ? 300 : 310, .15);
      _squeeze.move(0, 240, 0);
      if (widget.selector) _pressure.move(1, 320, .37);
    }
    if (_glass && widget.selector && up) {
      _pressure.move(0, 360, .40);
    }

    if (_glass && old.dragOffset != widget.dragOffset) {
      final dx = widget.dragOffset;
      final sway = .0108 * dx / (1 + .0004 * dx.abs());
      _sway.move(
        sway.clamp(-2.0, 2.0),
        released ? 360 : 150,
        released ? .4 : 0,
      );
    }
    if (widget.tracking) {
      _turn = null;
      if (widget.selector) {
        // Let the lens follow the finger through a short spring. The hit
        // target and the selected index always use the real pointer.
        if (moved || !old.tracking) {
          _lead.move(widget.position, 150, .14);
        }
      } else {
        // Sliders and switches keep exact value-to-thumb alignment.
        _dragDistance += (widget.position - old.position) * widget.unitWidth;
        _lead.snap(widget.position);
        _tail.snap(widget.position);
      }
    } else if (moved || released) {
      _lead.move(widget.position, widget.selector ? 350 : 255, .15);
      if (!widget.selector) {
        // Swap the leading side only when the two edges have caught up.
        // Flipping it immediately would turn a stretch into a pinch in one frame.
        final direction = (widget.position - _lead.value).sign;
        _turn = direction;
        _tail.move(widget.position, 335, .35);
      }
    }

    // The clock can already be asleep after a long, stationary press.
    if (!_ticker.isActive &&
        (up ||
            down ||
            moved ||
            released ||
            widget.dragOffset != old.dragOffset)) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
  }

  void _step(double dt, double thumbSpeed) {
    for (final spring in _springs) {
      spring.advance(dt);
    }
    final turn = _turn;
    if (turn != null && (_lead.value - _tail.value) * turn >= 0) {
      _heading = turn;
      _turn = null;
    }
    // A steady drag relaxes. A stop or reversal lets the slower average
    // overtake the instantaneous speed, squeezing the lens from both sides.
    final speed = widget.tracking ? thumbSpeed : 0.0;
    _speed += (speed - _speed) * (1 - math.exp(-dt / .045));
    _cruise += (_speed.abs() - _cruise) * (1 - math.exp(-dt / .16));

    if (_lift.target == 1) {
      _raisedFor += dt;
      final remaining =
          (_lead.value - widget.position).abs() * widget.unitWidth;
      // Let a short press finish lifting before the lens falls into its slot.
      final canSettle = widget.selector
          ? remaining <= .025 * (widget.itemCount! - 1) * widget.unitWidth
          : _raisedFor >= .20 && remaining < 8;
      if (!widget.pressed && canSettle) {
        _lift.move(0, widget.selector ? 300 : 345, widget.selector ? .15 : .22);
        if (widget.selector && _pressure.target == 1) {
          _pressure.move(0, 360, .40);
        }
        if (!widget.selector) _squeeze.move(0, 545, .44, impulse: -2.6);
      }
    }
  }

  void _tick(Duration elapsed) {
    final seconds = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    if (seconds == 0) return;
    final thumbSpeed = _dragDistance / seconds;
    _dragDistance = 0;
    // Round the microsecond clock to the nearest 120 Hz interval count.
    // A 16,667 µs frame must take two samples even though it spans 2.00004
    // intervals. Always integrate the full elapsed time.
    final steps = (seconds * 120).round().clamp(1, 120);
    for (var i = 0; i < steps; i++) {
      _step(seconds / steps, thumbSpeed);
    }
    if (_springs.every((s) => s.simulation == null) &&
        _speed.abs() < 1 &&
        _cruise < 1) {
      _speed = _cruise = 0;
      _ticker.stop();
    }
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.itemCount;
    if (count != null) {
      // The upstream oscillator expects alignment in [-1, 1], not tab indices.
      double alignment(double position) =>
          2 * position / math.max(1, count - 1) - 1;
      return IndicatorJellyBuilder(
        lead: alignment(_lead.value),
        target: alignment(widget.position),
        itemCount: count,
        cellWidth: widget.unitWidth,
        dragging: widget.tracking,
        teleportEpoch: count,
        physics: _glass
            ? IndicatorJellyPhysics.native
            : IndicatorJellyPhysics.disabled,
        builder: (_, jelly, _) => widget.builder((
          position: _lead.value,
          lift: _lift.value.clamp(0.0, 1.05),
          stretch: 0,
          pressure: _pressure.value,
          sway: _sway.value,
          jelly: jelly,
        )),
      );
    }
    // The trailing edge catches up later and can pass the front on landing.
    // Limit separation in pixels so a wide two-tab bar stays readable.
    final gap = (_lead.value - _tail.value) * _heading;
    final travel = .34 * gap / (.32 + gap.abs());
    final drag = ((_speed.abs() - _cruise) / 2400).clamp(-.19, .20);
    final stretch = (travel + drag + _squeeze.value).clamp(-.23, .30);
    return widget.builder((
      position: _lead.value,
      jelly: IndicatorJelly.identity,
      lift: _lift.value.clamp(0.0, 1.05),
      stretch: stretch,
      pressure: 0,
      sway: 0,
    ));
  }
}
