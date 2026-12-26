import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

/// Give the sheet one scroll position. Use [sliverBuilder] for lazy lists and
/// [fill] for independently scrolling viewports such as the chat or carousel.
Future<T?> showReaderSheet<T>({
  required BuildContext context,
  WidgetBuilder? builder,
  WidgetBuilder? sliverBuilder,
  WidgetBuilder? headerBuilder,
  WidgetBuilder? footerBuilder,
  bool fill = false,
  double minFillHeight = 220,
  double initialHeight = .46,
  double liquidScrimOpacity = .34,
}) {
  assert((builder == null) != (sliverBuilder == null));
  assert(!fill || builder != null);
  final l10n = L10n.of(context);
  final close = MaterialLocalizations.of(context).closeButtonTooltip;
  return ui.showAnxSheetRoute<T>(
    context,
    closeLabel: close,
    liquidScrimOpacity: liquidScrimOpacity,
    builder: (context) {
      final Widget body;
      if (sliverBuilder != null) {
        body = Builder(builder: sliverBuilder);
      } else if (fill) {
        // A shrinking sheet can become shorter than a chat composer or
        // toolbar. Let it scroll at that point instead of squeezing the footer.
        body = SliverLayoutBuilder(builder: (context, constraints) {
          final height = constraints.viewportMainAxisExtent -
              constraints.precedingScrollExtent -
              16;
          return SliverToBoxAdapter(
            child: SizedBox(
              height: height.clamp(minFillHeight, double.infinity),
              child: MediaQuery.removeViewInsets(
                context: context,
                removeBottom: true,
                child: PrimaryScrollController.none(
                    child: Builder(builder: builder!)),
              ),
            ),
          );
        });
      } else {
        body = SliverToBoxAdapter(child: Builder(builder: builder!));
      }
      return Material(
        type: MaterialType.transparency,
        child: ui.AnxSnapSheet(
          initialHeight: initialHeight,
          expandLabel: l10n.aiHintExpand,
          collapseLabel: l10n.aiHintCollapse,
          onDismiss: () => Navigator.of(context).pop(),
          header:
              headerBuilder == null ? null : Builder(builder: headerBuilder),
          bodySliver: body,
          footer:
              footerBuilder == null ? null : Builder(builder: footerBuilder),
        ),
      );
    },
  );
}
