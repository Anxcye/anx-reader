import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/widgets.dart';

import 'controls.dart';
import 'material_surface.dart';
import 'theme.dart';

bool _dockSheet(BuildContext context) => MediaQuery.sizeOf(context).width < 600;

/// Shares the same edge treatment between modal sheets and shelf drag actions.
/// The material extends behind the home indicator while controls remain safe.
class AnxSheetSurface extends StatelessWidget {
  const AnxSheetSurface({
    required this.child,
    this.minimumBottomInset = 0,
    super.key,
  });
  final double minimumBottomInset;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final corners = s.corners(32);
    final radius = _dockSheet(context)
        ? BorderRadius.vertical(top: corners.topLeft)
        : corners;
    return AnxOverlaySurface(
      radius: radius,
      child: SafeArea(
        minimum: EdgeInsets.only(bottom: minimumBottomInset),
        top: false,
        left: false,
        right: false,
        child: child,
      ),
    );
  }
}

/// One bounded overlay material for sheets and side drawers. Both retain a
/// high-contrast tint over arbitrary content, without blurring soft/ink modes.
class AnxOverlaySurface extends StatelessWidget {
  const AnxOverlaySurface({
    required this.radius,
    required this.child,
    super.key,
  });

  final BorderRadius radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final glass = AnxMaterial.of(context) != AnxOptics.solid;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: s.ink
            ? null
            : const [
                BoxShadow(
                  color: Color(0x24091631),
                  blurRadius: 30,
                  offset: Offset(0, 8),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: AnxMaterialBackdrop(
          radius: radius,
          dim: s.dark ? .16 : 0,
          fallbackSigma: 14,
          child: Container(
            decoration: BoxDecoration(
              color: glass ? null : s.panel,
              gradient: glass
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        s.panel.withValues(alpha: .86),
                        s.panel.withValues(alpha: .77),
                      ],
                    )
                  : null,
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: s.ink
                    ? s.text
                    : glass
                    ? const Color(0x60ffffff)
                    : s.line,
                width: s.ink ? 1.5 : 1,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A single scroll position moves the sheet before scrolling its content.
/// Heights are fractions of the available area after SafeArea and keyboard.
class AnxSnapSheet extends StatefulWidget {
  const AnxSnapSheet({
    required this.expandLabel,
    required this.collapseLabel,
    required this.onDismiss,
    this.children = const [],
    this.bodySliver,
    super.key,
    this.header,
    this.footer,
    this.initialHeight = .46,
    this.expandedHeight = .96,
  }) : assert(bodySliver == null || children.length == 0),
       assert(
         initialHeight > 0 &&
             initialHeight < expandedHeight &&
             expandedHeight <= 1,
       );

  final double initialHeight, expandedHeight;
  final String expandLabel, collapseLabel;
  final VoidCallback onDismiss;
  final Widget? header;

  /// Optional fixed actions; only the content scrolls behind the grip.
  final Widget? footer;

  /// A lazy list or sliver group sharing the sheet's drag position.
  final Widget? bodySliver;
  final List<Widget> children;

  @override
  State<AnxSnapSheet> createState() => _AnxSnapSheetState();
}

class _AnxSnapSheetState extends State<AnxSnapSheet> {
  final _extent = DraggableScrollableController();
  bool closing = false;
  bool keyboardVisible = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final open = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (open && !keyboardVisible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !closing && keyboardVisible && _extent.isAttached) {
          _extent.jumpTo(widget.expandedHeight);
        }
      });
    }
    keyboardVisible = open;
  }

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
          final content = ScrollConfiguration(
            behavior: behavior.copyWith(
              overscroll: false,
              dragDevices: {...behavior.dragDevices, PointerDeviceKind.mouse},
            ),
            child: CustomScrollView(
              controller: scroll,
              physics: const ClampingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                PinnedHeaderSliver(
                  child: ListenableBuilder(
                    listenable: scroll,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _grip(s, scroll),
                        if (widget.header != null) widget.header!,
                      ],
                    ),
                    builder: (context, child) {
                      // Add contrast only when list items pass beneath the pinned controls.
                      final overlap = scroll.hasClients && scroll.offset > 0;
                      return ClipRect(
                        child: ColoredBox(
                          color:
                              overlap ||
                                  AnxMaterial.of(context) == AnxOptics.solid
                              ? s.panel
                              : s.panel.withValues(alpha: 0),
                          child: child!,
                        ),
                      );
                    },
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  sliver:
                      widget.bodySliver ??
                      SliverList.list(children: widget.children),
                ),
              ],
            ),
          );
          return AnxSheetSurface(
            key: const ValueKey('sheetBody'),
            child: widget.footer == null
                ? content
                : LayoutBuilder(
                    builder: (context, constraints) {
                      // Permit the sheet to close below the footer's natural
                      // height without producing a transient flex overflow.
                      final footer = constraints.maxHeight < 180
                          ? const SizedBox.shrink()
                          : ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: constraints.maxHeight * .65,
                              ),
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  6,
                                  20,
                                  8,
                                ),
                                child: widget.footer!,
                              ),
                            );
                      return Column(
                        children: [
                          Expanded(child: content),
                          footer,
                        ],
                      );
                    },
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
    this.liquidScrimOpacity = .34,
    super.key,
  }) : assert(liquidScrimOpacity >= 0 && liquidScrimOpacity <= 1);
  final Animation<double> animation;
  final String dismissLabel;
  final VoidCallback onDismiss;
  final double liquidScrimOpacity;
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
                : const Color(0xff09151d).withValues(
                    alpha:
                        (s.liquid ? widget.liquidScrimOpacity : .34) *
                        exposure.value *
                        progress.value,
                  ),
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

/// A modal route with a single keyboard-aware scroll position and focus scope.
Future<T?> showAnxSheet<T>(
  BuildContext context, {
  required String closeLabel,
  required String expandLabel,
  required String collapseLabel,
  required WidgetBuilder sliverBuilder,
  WidgetBuilder? headerBuilder,
  double initialHeight = .55,
}) {
  return showAnxSheetRoute<T>(
    context,
    closeLabel: closeLabel,
    builder: (context) => AnxSnapSheet(
      expandLabel: expandLabel,
      collapseLabel: collapseLabel,
      onDismiss: () => Navigator.of(context).pop(),
      initialHeight: initialHeight,
      header: headerBuilder == null ? null : Builder(builder: headerBuilder),
      bodySliver: Builder(builder: sliverBuilder),
    ),
  );
}

Future<T?> showAnxSheetRoute<T>(
  BuildContext context, {
  required String closeLabel,
  required WidgetBuilder builder,
  double liquidScrimOpacity = .34,
}) {
  final s = AnxTheme.maybeOf(context);
  final motion =
      (s?.motion ?? true) && !MediaQuery.disableAnimationsOf(context);
  final dark =
      s?.dark ?? MediaQuery.platformBrightnessOf(context) == Brightness.dark;
  final localizations = Localizations.localeOf(context);
  final canSample = AnxBackdropScope.allows(context);
  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: false,
    barrierDismissible: true,
    barrierLabel: closeLabel,
    barrierColor: const Color(0x00000000),
    transitionDuration: motion ? AnxMotion.enter : Duration.zero,
    pageBuilder: (context, animation, _) {
      void close() => Navigator.of(context).pop();
      return Localizations.override(
        context: context,
        locale: localizations,
        child: AnxTheme(
          display: s?.display ?? Display.soft,
          dark: dark,
          motion: motion,
          accentColor: s?.accentColor,
          study: s?.study,
          cornerRadius: s?.cornerRadius,
          child: AnxBackdropScope(
            canSample: canSample,
            child: AnxSheetLayer(
              animation: motion ? animation : const AlwaysStoppedAnimation(1.0),
              dismissLabel: closeLabel,
              onDismiss: close,
              liquidScrimOpacity: liquidScrimOpacity,
              child: SafeArea(
                bottom: !_dockSheet(context),
                minimum: _dockSheet(context)
                    ? const EdgeInsets.only(top: 8)
                    : const EdgeInsets.all(8),
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: _dockSheet(context) ? double.infinity : 560,
                    ),
                    child: Builder(builder: builder),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
