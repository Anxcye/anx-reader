import 'package:flutter/widgets.dart';

import 'indicators.dart';
import 'line_icon.dart';
import 'number.dart';
import 'theme.dart';

class AnxTooltip extends StatelessWidget {
  const AnxTooltip({required this.message, required this.child, super.key});
  final String message;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return RawTooltip(
      semanticsTooltip: message,
      hoverDelay: const Duration(milliseconds: 400),
      animationStyle: s.motion
          ? const AnimationStyle(
              duration: Duration(milliseconds: 150),
              reverseDuration: Duration(milliseconds: 90),
            )
          : AnimationStyle.noAnimation,
      tooltipBuilder: (_, animation) => FadeTransition(
        opacity: animation,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 280),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: s.text, borderRadius: s.corners(12)),
          child: Text(message, style: type(13, color: s.panel)),
        ),
      ),
      child: child,
    );
  }
}

class AnxCountBadge extends StatelessWidget {
  const AnxCountBadge({required this.count, required this.child, super.key})
    : assert(count >= 0);
  final int count;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final style = type(11, color: s.onAccent, weight: 700);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        if (count > 0)
          PositionedDirectional(
            top: -3,
            end: -6,
            child: IgnorePointer(
              child: Semantics(
                label: '$count',
                excludeSemantics: true,
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 22,
                    minHeight: 22,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: s.accent,
                    border: Border.all(color: s.panel, width: 2),
                    borderRadius: s.corners(14),
                  ),
                  child: count > 99
                      ? Text('99+', style: style)
                      : AnxNumber(count, style: style),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A single pulse covers the entire placeholder, including custom layouts.
class AnxSkeleton extends StatefulWidget {
  const AnxSkeleton({required this.label, required this.child, super.key});
  final Widget child;
  final String label;
  @override
  State<AnxSkeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<AnxSkeleton>
    with SingleTickerProviderStateMixin {
  late final pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 980),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AnxTheme.of(context).motion) {
      if (!pulse.isAnimating) pulse.repeat(reverse: true);
    } else {
      pulse.stop();
    }
  }

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    excludeSemantics: true,
    child: IgnorePointer(
      child: AnxTheme.of(context).motion
          ? FadeTransition(
              opacity: Tween(begin: .46, end: 1.0).animate(pulse),
              child: widget.child,
            )
          : widget.child,
    ),
  );
}

class AnxPlaceholder extends StatelessWidget {
  const AnxPlaceholder({this.width, this.height = 12, super.key});
  final double? width;
  final double height;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: s.corners(9),
        color: s.ink ? s.panel : s.track,
        border: s.ink ? Border.all(color: s.text) : null,
      ),
    );
  }
}

class AnxStatusView extends StatelessWidget {
  const AnxStatusView({
    required this.title,
    required this.glyph,
    this.detail,
    this.action,
    super.key,
  });
  final String title;
  final AnxGlyph glyph;
  final String? detail;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnxLineIcon(glyph, size: 32, color: s.accent, strokeWidth: 1.5),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: type(16, weight: 650, color: s.text),
        ),
        if (detail != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              detail!,
              textAlign: TextAlign.center,
              style: type(13, color: s.secondary),
            ),
          ),
        if (action != null)
          Padding(padding: const EdgeInsets.only(top: 14), child: action),
      ],
    );
  }
}

class AnxBanner extends StatelessWidget {
  const AnxBanner({
    required this.title,
    required this.glyph,
    this.detail,
    this.progress,
    this.trailing,
    super.key,
  }) : assert(progress == null || progress >= 0 && progress <= 1);
  final String title;
  final AnxGlyph glyph;
  final String? detail;
  final double? progress;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: s.tint(s.dark ? .19 : .085),
          borderRadius: s.corners(22),
          border: s.ink ? Border.all(color: s.text) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AnxLineIcon(glyph, size: 23, color: s.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: type(16, color: s.text, weight: 650),
                  ),
                ),
                if (progress != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 6),
                    child: Text(
                      '${(progress! * 100).round()}%',
                      style: type(14, color: s.accent, weight: 650),
                    ),
                  ),
                ?trailing,
              ],
            ),
            if (detail != null)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(detail!, style: type(13, color: s.secondary)),
              ),
            if (progress != null) ...[
              const SizedBox(height: 15),
              AnxProgress(
                label: title,
                value: progress,
                trackColor: s.tint(s.dark ? .35 : .2),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
