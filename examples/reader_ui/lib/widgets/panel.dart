import 'package:flutter/widgets.dart';
import 'theme.dart';
import 'material_surface.dart';

enum PanelStyle { flat, raised, inset }

class AnxPanel extends StatelessWidget {
  const AnxPanel({
    required this.child,
    this.border = 0,
    this.overlay = false,
    this.style = PanelStyle.raised,
    super.key,
  });
  final Widget child;
  final int border;
  final bool overlay;
  final PanelStyle style;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final raised = style == PanelStyle.raised;
    final inset = style == PanelStyle.inset;
    final glass =
        raised && overlay && AnxMaterial.of(context) != AnxOptics.solid;
    final corner = overlay
        ? 30.0
        : raised
        ? 22.0
        : inset
        ? 16.0
        : 12.0;
    final radius = s.corners(corner);
    final edge = s.ink
        ? s.text
        : border == 1
        ? s.accent
        : glass
        ? const Color(0xbfffffff)
        : s.track;
    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: glass
            ? null
            : inset
            ? s.wash
            : s.panel,
        gradient: glass
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  s.panel.withValues(alpha: overlay ? .89 : .82),
                  s.panel.withValues(alpha: overlay ? .74 : .48),
                ],
              )
            : null,
        border: Border.all(
          color: edge,
          width: border == 1
              ? 2.6
              : s.ink
              ? 1.4
              : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(
              (radius.topLeft.x - 4).clamp(0.0, corner),
            ),
            border: border == 2
                ? Border.all(color: s.ink ? s.text : s.accent)
                : null,
          ),
          child: Padding(
            padding: EdgeInsets.all(overlay ? 15 : 11),
            child: child,
          ),
        ),
      ),
    );
    if (raised && overlay) {
      content = AnxMaterialBackdrop(
        radius: radius,
        dim: s.dark ? .16 : 0,
        fallbackSigma: 14,
        child: content,
      );
    }
    if (inset || (raised && s.ink)) {
      content = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border(
            top: inset
                ? BorderSide(width: 3, color: s.ink ? s.text : s.track)
                : BorderSide.none,
            bottom: raised
                ? BorderSide(width: 3, color: s.text)
                : BorderSide.none,
          ),
        ),
        child: content,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: s.ink || !raised
            ? null
            : [
                BoxShadow(
                  color: const Color(
                    0xff111532,
                  ).withValues(alpha: overlay ? .16 : .08),
                  offset: const Offset(0, 6),
                  blurRadius: overlay ? 30 : 16,
                ),
              ],
      ),
      child: ClipRRect(borderRadius: radius, child: content),
    );
  }
}

Future<T?> showAnxDialog<T>(
  BuildContext context, {
  required String closeLabel,
  required WidgetBuilder builder,
  double maxWidth = 354,
}) {
  final s = AnxTheme.of(context);
  final locale = Localizations.localeOf(context);
  final canSample = AnxBackdropScope.allows(context);
  return Navigator.of(context).push(
    anxDialogRoute<T>(
      closeLabel: closeLabel,
      motion: AnxMaterial.motion(context),
      ink: s.ink,
      liveBackdrop: AnxMaterial.of(context) != AnxOptics.solid,
      pageBuilder: (context, _, _) => Localizations.override(
        context: context,
        locale: locale,
        child: AnxTheme(
          display: s.display,
          dark: s.dark,
          motion: s.motion,
          accentColor: s.accentColor,
          cornerRadius: s.cornerRadius,
          child: AnxBackdropScope(
            canSample: canSample,
            child: SafeArea(
              minimum: const EdgeInsets.all(22),
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxWidth),
                    child: SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: AnxPanel(
                        overlay: true,
                        child: Builder(builder: builder),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A route shared by compact panels and host dialogs with pinned actions.
/// Callers doing asynchronous work can keep and remove this exact route.
RawDialogRoute<T> anxDialogRoute<T>({
  required String closeLabel,
  required bool motion,
  required bool ink,
  required RoutePageBuilder pageBuilder,
  bool liveBackdrop = false,
  bool barrierDismissible = true,
}) {
  return RawDialogRoute<T>(
    pageBuilder: pageBuilder,
    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
    barrierDismissible: barrierDismissible,
    barrierLabel: closeLabel,
    barrierColor: ink ? const Color(0x24000000) : const Color(0x55101628),
    transitionDuration: motion
        ? const Duration(milliseconds: 200)
        : Duration.zero,
    transitionBuilder: (_, animation, _, child) {
      if (!motion) return child;
      final progress = animation.drive(CurveTween(curve: AnxMotion.settle));
      final scale = ScaleTransition(
        scale: Tween(
          begin: liveBackdrop ? .55 : .94,
          end: 1.0,
        ).animate(progress),
        child: child,
      );
      return liveBackdrop
          ? scale
          : FadeTransition(opacity: progress, child: scale);
    },
  );
}
