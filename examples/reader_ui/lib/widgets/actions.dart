import 'dart:math' as math;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'controls.dart';
import 'feedback.dart';
import 'line_icon.dart';
import 'popover.dart';
import 'theme.dart';

class AnxMenuItem {
  const AnxMenuItem(
    this.label,
    this.glyph,
    this.onTap, {
    this.destructive = false,
  }) : children = const [];
  const AnxMenuItem.submenu(this.label, this.glyph, this.children)
    : onTap = null,
      destructive = false;
  final bool destructive;
  final String label;
  final AnxGlyph glyph;
  final VoidCallback? onTap;
  final List<AnxMenuItem> children;
  Color color(AnxTheme s) => destructive && !s.ink
      ? (s.dark ? const Color(0xffffaaa0) : const Color(0xffab3027))
      : s.accent;
}

/// Nested choices share a single bounded popover on compact screens.
class AnxContextMenu extends StatelessWidget {
  const AnxContextMenu({
    required this.items,
    required this.label,
    required this.closeLabel,
    required this.anchorBuilder,
    this.longPress = true,
    super.key,
  });
  final List<AnxMenuItem> items;
  final String label, closeLabel;
  final AnxPopoverBuilder anchorBuilder;
  final bool longPress;
  @override
  Widget build(BuildContext context) => AnxPopover(
    label: label,
    dismissLabel: closeLabel,
    preferredHeight: 234,
    width: 248,
    anchorBuilder: (context, open) => CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.contextMenu): open,
        const SingleActivator(LogicalKeyboardKey.f10, shift: true): open,
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTap: open,
        onLongPress: longPress ? open : null,
        child: anchorBuilder(context, open),
      ),
    ),
    contentBuilder: (context, close) => _MenuTree(items: items, close: close),
  );
}

class _MenuTree extends StatefulWidget {
  const _MenuTree({required this.items, required this.close});
  final List<AnxMenuItem> items;
  final VoidCallback close;
  @override
  State<_MenuTree> createState() => _MenuTreeState();
}

class _MenuTreeState extends State<_MenuTree> {
  final path = <AnxMenuItem>[];
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    void previous() => setState(() => path.removeLast());
    Widget row(AnxMenuItem item) {
      final group = item.children.isNotEmpty;
      return AnxPress(
        label: item.label,
        onTap: group
            ? () => setState(() => path.add(item))
            : item.onTap == null
            ? null
            : () {
                widget.close();
                item.onTap!();
              },
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              AnxLineIcon(item.glyph, size: 19, color: item.color(s)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item.label,
                  style: type(14, color: s.text, weight: 550),
                ),
              ),
              if (group)
                AnxLineIcon(
                  rtl ? AnxGlyph.left : AnxGlyph.right,
                  size: 16,
                  color: s.secondary,
                ),
            ],
          ),
        ),
      );
    }

    return CallbackShortcuts(
      bindings: {
        if (path.isNotEmpty)
          SingleActivator(
            rtl ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft,
          ): previous,
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (path.isNotEmpty) ...[
            AnxPress(
              label: path.last.label,
              onTap: previous,
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    AnxLineIcon(
                      rtl ? AnxGlyph.right : AnxGlyph.left,
                      size: 18,
                      color: s.secondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        path.last.label,
                        style: type(14, weight: 650, color: s.secondary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(height: 1, color: s.line),
          ],
          ...(path.isEmpty ? widget.items : path.last.children).map(row),
        ],
      ),
    );
  }
}

/// Reveals actions without committing a destructive gesture.
class AnxSwipeActions extends StatefulWidget {
  const AnxSwipeActions({
    required this.child,
    required this.actions,
    required this.showLabel,
    required this.hideLabel,
    this.bothDirections = false,
    this.maintainChildWidth = false,
    super.key,
  }) : assert(actions.length > 0);
  final Widget child;
  final List<AnxMenuItem> actions;
  final String showLabel, hideLabel;
  final bool bothDirections, maintainChildWidth;
  @override
  State<AnxSwipeActions> createState() => _SwipeState();
}

class _SwipeState extends State<AnxSwipeActions>
    with SingleTickerProviderStateMixin {
  late final slide = AnimationController(vsync: this);
  bool open = false;
  bool leading = false;
  void settle(bool reveal) {
    open = reveal;
    final target = open ? 1.0 : 0.0;
    if (AnxTheme.of(context).motion) {
      slide.animateTo(
        target,
        duration: const Duration(milliseconds: 210),
        curve: AnxMotion.settle,
      );
    } else {
      slide.value = target;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AnxTheme.of(context).motion && slide.isAnimating) settle(open);
  }

  @override
  void dispose() {
    slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final forward = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
    int getSign() => leading ? forward : -forward;
    return LayoutBuilder(
      builder: (context, c) {
        final extent = math.min(c.maxWidth * .8, widget.actions.length * 62.0);
        return TapRegion(
          onTapOutside: (_) {
            if (open) settle(false);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) => slide.stop(),
            onHorizontalDragUpdate: (d) {
              if (extent <= 0) return;
              if (widget.bothDirections && slide.value == 0) {
                leading = forward * d.delta.dx > 0;
              }
              slide.value += getSign() * d.delta.dx / extent;
            },
            onHorizontalDragCancel: () => settle(open),
            onHorizontalDragEnd: (d) {
              final speed = getSign() * d.velocity.pixelsPerSecond.dx;
              settle(speed.abs() > 350 ? speed > 0 : slide.value > .45);
            },
            child: AnimatedBuilder(
              animation: slide,
              child: widget.child,
              builder: (_, child) {
                final shown = slide.value > 0;
                final distance = extent * slide.value;
                final foreground = GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: shown ? () => settle(false) : null,
                  child: AbsorbPointer(absorbing: shown, child: child),
                );
                return Semantics(
                  customSemanticsActions: {
                    CustomSemanticsAction(
                      label: shown ? widget.hideLabel : widget.showLabel,
                    ): () =>
                        settle(!shown),
                  },
                  child: ClipRect(
                    child: Stack(
                      children: [
                        if (shown)
                          PositionedDirectional(
                            start: leading ? 0 : null,
                            end: leading ? null : 0,
                            top: 0,
                            bottom: 0,
                            width: distance,
                            child: ClipRect(
                              child: OverflowBox(
                                alignment: leading
                                    ? AlignmentDirectional.centerEnd
                                    : AlignmentDirectional.centerStart,
                                minWidth: extent,
                                maxWidth: extent,
                                child: Row(
                                  children: [
                                    for (final action in widget.actions)
                                      Expanded(
                                        child: AnxTooltip(
                                          message: action.label,
                                          child: AnxPress(
                                            label: action.label,
                                            onTap: action.onTap == null
                                                ? null
                                                : () {
                                                    settle(false);
                                                    action.onTap!();
                                                  },
                                            child: Container(
                                              alignment: Alignment.center,
                                              margin: const EdgeInsets.all(3),
                                              decoration: BoxDecoration(
                                                color: s.ink
                                                    ? s.panel
                                                    : Color.lerp(
                                                        s.panel,
                                                        action.color(s),
                                                        .12,
                                                      ),
                                                borderRadius: s.corners(15),
                                                border: s.ink
                                                    ? Border.all(color: s.text)
                                                    : null,
                                              ),
                                              child: AnxLineIcon(
                                                action.glyph,
                                                color: action.color(s),
                                                size: 21,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        if (widget.maintainChildWidth)
                          Transform.translate(
                            offset: Offset(getSign() * distance, 0),
                            child: foreground,
                          )
                        else
                          Padding(
                            padding: EdgeInsetsDirectional.only(
                              start: leading ? distance : 0,
                              end: leading ? 0 : distance,
                            ),
                            child: foreground,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
