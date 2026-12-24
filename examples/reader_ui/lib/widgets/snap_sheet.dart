import 'dart:ui' show PointerDeviceKind, ImageFilter;

import 'package:flutter/widgets.dart';

import 'controls.dart';
import 'theme.dart';

/// A single scroll position moves the sheet before scrolling its content.
/// Heights are fractions of the available area after SafeArea and keyboard.
class AnxSnapSheet extends StatefulWidget {
  const AnxSnapSheet({
    required this.expandLabel,
    required this.collapseLabel,
    required this.onDismiss,
    required this.children,
    super.key,
    this.header,
    this.initialHeight = .46,
    this.expandedHeight = .96,
  }) : assert(
         initialHeight > 0 &&
             initialHeight < expandedHeight &&
             expandedHeight <= 1,
       );

  final double initialHeight, expandedHeight;
  final String expandLabel, collapseLabel;
  final VoidCallback onDismiss;
  final Widget? header;
  final List<Widget> children;

  @override
  State<AnxSnapSheet> createState() => _AnxSnapSheetState();
}

class _AnxSnapSheetState extends State<AnxSnapSheet> {
  final _extent = DraggableScrollableController();
  bool closing = false;

  @override
  void dispose() {
    _extent.dispose();
    super.dispose();
  }

  Widget _grip(AnxTheme s, ScrollController scroll) => ListenableBuilder(
    listenable: _extent,
    builder: (context, _) {
      final expanded =
          _extent.isAttached &&
          _extent.size > (widget.initialHeight + widget.expandedHeight) / 2;
      return AnxPress(
        key: const ValueKey('sheetGrip'),
        label: expanded ? widget.collapseLabel : widget.expandLabel,
        onTap: () {
          if (!scroll.hasClients || !_extent.isAttached) {
            return;
          }
          if (scroll.offset != 0) scroll.jumpTo(0);
          final target = expanded
              ? widget.initialHeight
              : widget.expandedHeight;
          if (!s.motion) {
            _extent.jumpTo(target);
          } else {
            _extent.animateTo(
              target,
              duration: const Duration(milliseconds: 230),
              curve: Curves.easeOutCubic,
            );
          }
        },
        child: SizedBox(
          height: 32,
          child: Center(
            child: Container(
              width: 42,
              height: 5,
              decoration: BoxDecoration(
                color: s.ink ? s.text : s.secondary.withValues(alpha: .55),
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final behavior = ScrollConfiguration.of(context);
    return NotificationListener<DraggableScrollableNotification>(
      onNotification: (event) {
        if (event.depth == 0 && event.extent == 0 && !closing) {
          closing = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && ModalRoute.isCurrentOf(context) == true) {
              widget.onDismiss();
            }
          });
        }
        return false;
      },
      child: DraggableScrollableSheet(
        controller: _extent,
        expand: false,
        minChildSize: 0,
        initialChildSize: widget.initialHeight,
        maxChildSize: widget.expandedHeight,
        snap: true,
        snapSizes: [widget.initialHeight],
        // Flutter requires a positive duration. A single frame has no intermediate poses.
        snapAnimationDuration: Duration(milliseconds: s.motion ? 205 : 1),
        builder: (context, scroll) {
          final surface = s.panel;
          return DecoratedBox(
            key: const ValueKey('sheetBody'),
            decoration: BoxDecoration(
              borderRadius: s.corners(32),
              boxShadow: s.ink
                  ? null
                  : const [
                      BoxShadow(
                        color: Color(0x28091631),
                        blurRadius: 30,
                        offset: Offset(0, 8),
                      ),
                    ],
            ),
            child: ClipRRect(
              borderRadius: s.corners(32),
              child: BackdropFilter(
                enabled: s.liquid,
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: s.corners(32),
                    border: Border.all(
                      color: s.ink
                          ? s.text
                          : s.liquid
                          ? const Color(0x90ffffff)
                          : s.line,
                      width: s.ink ? 1.5 : 1,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: s.liquid ? null : surface,
                      gradient: s.liquid
                          ? LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: const [0, .25, 1],
                              colors: [
                                surface,
                                surface.withValues(alpha: .86),
                                surface.withValues(alpha: .72),
                              ],
                            )
                          : null,
                    ),
                    child: ScrollConfiguration(
                      behavior: behavior.copyWith(
                        overscroll: false,
                        dragDevices: {
                          ...behavior.dragDevices,
                          PointerDeviceKind.mouse,
                        },
                      ),
                      child: CustomScrollView(
                        controller: scroll,
                        physics: const ClampingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        slivers: [
                          PinnedHeaderSliver(
                            child: ColoredBox(
                              color: surface,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _grip(s, scroll),
                                  if (widget.header != null) widget.header!,
                                ],
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                            sliver: SliverList.list(children: widget.children),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The scrim follows both the presentation and the part of a drag below
/// the first detent. Only the scrim rebuilds while the sheet is dragged.
class AnxSheetLayer extends StatefulWidget {
  const AnxSheetLayer({
    required this.animation,
    required this.dismissLabel,
    required this.onDismiss,
    required this.child,
    super.key,
  });
  final Animation<double> animation;
  final String dismissLabel;
  final VoidCallback onDismiss;
  final Widget child;
  @override
  State<AnxSheetLayer> createState() => _AnxSheetLayerState();
}

class _AnxSheetLayerState extends State<AnxSheetLayer> {
  final exposure = ValueNotifier(1.0);
  @override
  void dispose() {
    exposure.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final progress = widget.animation.drive(
      CurveTween(curve: AnxMotion.settle),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        ListenableBuilder(
          listenable: Listenable.merge([exposure, progress]),
          builder: (_, _) => ModalBarrier(
            semanticsLabel: widget.dismissLabel,
            onDismiss: widget.onDismiss,
            color: s.ink
                ? const Color(0x24000000)
                : const Color(
                    0xff09151d,
                  ).withValues(alpha: .34 * exposure.value * progress.value),
          ),
        ),
        NotificationListener<DraggableScrollableNotification>(
          onNotification: (event) {
            if (event.depth == 0 && s.motion) {
              exposure.value = (event.extent / event.initialExtent).clamp(0, 1);
            }
            return false;
          },
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 1),
                end: Offset.zero,
              ).animate(progress),
              child: widget.child,
            ),
          ),
        ),
      ],
    );
  }
}
