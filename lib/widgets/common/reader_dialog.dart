import 'dart:ui' show SemanticsRole;

import 'package:anx_reader/main.dart' show navigatorKey;
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

/// Services without a page context use the application navigator. Dialog
/// actions always receive a context inside the route they are closing.
Future<T?> showReaderDialog<T>({
  BuildContext? context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  VoidCallback? onDismiss,
}) async {
  final source = context ?? navigatorKey.currentContext;
  if (source == null || !source.mounted) return null;
  final navigator = Navigator.of(source, rootNavigator: true);
  final route = _readerRoute<T>(source, builder, barrierDismissible);
  try {
    return await navigator.push(route);
  } finally {
    onDismiss?.call();
  }
}

RawDialogRoute<T> _readerRoute<T>(
  BuildContext source,
  WidgetBuilder builder,
  bool dismissible,
) {
  final theme = ui.AnxTheme.maybeOf(source);
  final canSample = ui.AnxBackdropScope.allows(source);
  final navigator = Navigator.of(source, rootNavigator: true);
  final themes = InheritedTheme.capture(from: source, to: navigator.context);
  return ui.anxDialogRoute<T>(
    ink: theme?.ink ?? false,
    liveBackdrop:
        theme != null && ui.AnxMaterial.of(source) != ui.AnxOptics.solid,
    motion: theme?.motion ?? !MediaQuery.disableAnimationsOf(source),
    barrierDismissible: dismissible,
    closeLabel: MaterialLocalizations.of(source).modalBarrierDismissLabel,
    pageBuilder: (context, animation, secondary) => themes.wrap(
      ReaderComponentTheme.ensure(
        context,
        ui.AnxBackdropScope(
            canSample: canSample,
            child: SafeArea(
              minimum: const EdgeInsets.all(16),
              child: Padding(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(context).bottom),
                // Keep a visible dismissal gutter even for long lists. Base the
                // cap on the actual keyboard- and safe-area-adjusted space.
                child: LayoutBuilder(
                  builder: (context, constraints) => Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: dismissible
                            ? constraints.maxHeight * .86
                            : constraints.maxHeight,
                      ),
                      child: Builder(builder: builder),
                    ),
                  ),
                ),
              ),
            )),
      ),
    ),
  );
}

/// The loading indicator belongs to the operation. Another route may become
/// current while a system picker, sharing panel or sync operation is open.
Future<T> withReaderLoading<T>({
  BuildContext? context,
  required String label,
  required Future<T> Function() run,
}) async {
  final source = context ?? navigatorKey.currentContext;
  if (source == null || !source.mounted) return run();
  final navigator = Navigator.of(source, rootNavigator: true);
  final route = _readerRoute<void>(
    source,
    (_) => PopScope(
      canPop: false,
      child: ReaderDialog(
        maxWidth: 320,
        title: Text(label),
        content: ui.AnxProgress(label: label),
      ),
    ),
    false,
  );
  navigator.push(route);
  try {
    return await run();
  } finally {
    if (navigator.mounted && route.isActive) navigator.removeRoute(route);
  }
}

class ReaderDialog extends StatelessWidget {
  const ReaderDialog({
    super.key,
    this.title,
    this.content,
    this.actions = const [],
    this.maxWidth = 420,
    this.scrollableContent = false,
  });

  factory ReaderDialog.options(
      {required Widget title,
      required List<Widget> children,
      List<Widget> actions = const []}) {
    return ReaderDialog(
      title: title,
      actions: actions,
      content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children),
    );
  }

  final Widget? title, content;
  final List<Widget> actions;
  final double maxWidth;

  /// Let a lazy viewport own scrolling while the title and actions stay fixed.
  final bool scrollableContent;

  @override
  Widget build(BuildContext context) {
    final theme = ui.AnxTheme.of(context);
    final text = Theme.of(context).textTheme;
    final heading = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Semantics(
            namesRoute: true,
            header: true,
            child: DefaultTextStyle(
              style: text.titleLarge!.copyWith(
                fontSize: 19,
                fontWeight: FontWeight.w600,
                color: theme.text,
              ),
              child: title!,
            ),
          ),
        if (title != null && content != null) const SizedBox(height: 14),
      ],
    );
    final contents = DefaultTextStyle(
      style: text.bodyMedium!.copyWith(color: theme.text, height: 1.55),
      child: content ?? const SizedBox.shrink(),
    );
    final body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [heading, contents]);
    final footer = Padding(
      padding: const EdgeInsets.only(top: 20),
      child: OverflowBar(
        alignment: MainAxisAlignment.end,
        spacing: 10,
        overflowSpacing: 8,
        overflowAlignment: OverflowBarAlignment.end,
        children: actions,
      ),
    );
    return Semantics(
      role: SemanticsRole.dialog,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ui.AnxPanel(
          overlay: true,
          child: Material(
            type: MaterialType.transparency,
            child: LayoutBuilder(builder: (context, constraints) {
              // A keyboard or large text may leave less room than the footer.
              final pin = actions.isNotEmpty &&
                  constraints.maxHeight >
                      120 +
                          actions.length *
                              MediaQuery.textScalerOf(context).scale(58);
              if (scrollableContent && pin) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    heading,
                    Flexible(child: contents),
                    if (actions.isNotEmpty) footer,
                  ],
                );
              }
              if (!pin) {
                return SingleChildScrollView(
                  primary: false,
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [body, if (actions.isNotEmpty) footer]),
                );
              }
              return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                        child:
                            SingleChildScrollView(primary: false, child: body)),
                    footer,
                  ]);
            }),
          ),
        ),
      ),
    );
  }
}

class ReaderDialogAction extends StatelessWidget {
  const ReaderDialogAction(
      {super.key,
      required this.label,
      required this.onPressed,
      this.primary = false});
  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final s = ui.AnxTheme.of(context);
    return ui.AnxPress(
      label: label,
      onTap: onPressed,
      radius: 22,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 76),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        decoration: BoxDecoration(
          color: primary ? s.accent : s.wash,
          border: s.ink ? Border.all(color: s.text) : null,
          borderRadius: s.corners(22),
        ),
        child: Text(label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge!.copyWith(
                color: primary ? s.onAccent : s.text,
                fontWeight: FontWeight.w600)),
      ),
    );
  }
}
