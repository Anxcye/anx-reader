import 'package:anx_reader/widgets/common/progressive_sheet.dart';
import 'package:flutter/material.dart';

/// Keeps the reader and companion mounted in the same slots at every width.
/// Changing presentation changes constraints via [ProgressiveSheetHost], never
/// remounting the reading WebView.
class ReadingWorkspaceHost extends StatelessWidget {
  const ReadingWorkspaceHost({
    super.key,
    required this.reader,
    required this.panel,
    required this.visible,
    required this.expanded,
    this.expandOnKeyboard = true,
    this.atBottom = false,
    this.eInkMode = false,
    this.panelWidth = 0,
    this.panelHeight = 280,
    this.halfFraction = 0.48,
    this.fullFraction = 0.94,
    this.selectionAnchorRect,
    this.onExpandedChanged,
    this.onResize,
    this.onDismissBackdrop,
  });

  final Widget reader;
  final Widget panel;
  final bool visible;
  final bool expanded;
  final bool expandOnKeyboard;
  final bool atBottom;
  final bool eInkMode;
  final double panelWidth;
  final double panelHeight;
  final double halfFraction;
  final double fullFraction;
  final Rect? selectionAnchorRect;
  final ValueChanged<bool>? onExpandedChanged;
  final ValueChanged<double>? onResize;
  final VoidCallback? onDismissBackdrop;

  static bool usesSplit(double width) => ProgressiveSheetHost.usesSplit(width);

  static double effectiveWidth(double width, double preferred) =>
      ProgressiveSheetHost.effectiveWideWidth(width, preferred);

  @override
  Widget build(BuildContext context) {
    final detent = !visible
        ? SheetDetent.closed
        : (expanded ? SheetDetent.full : SheetDetent.half);

    return ProgressiveSheetHost(
      reader: reader,
      panel: panel,
      detent: detent,
      halfFraction: halfFraction,
      fullFraction: fullFraction,
      expandOnKeyboard: expandOnKeyboard,
      atBottomOnWide: atBottom,
      eInkMode: eInkMode,
      panelWidth: panelWidth,
      panelHeight: panelHeight,
      onResize: onResize,
      onDismissBackdrop: onDismissBackdrop,
      showBuiltInChrome: false,
      showGrabberWhenNoChrome: true,
      selectionAnchorRect: selectionAnchorRect,
      backdropKey: const ValueKey('reading-workspace-mobile-backdrop'),
      onDetentChanged: (next) {
        if (next == SheetDetent.closed) {
          onDismissBackdrop?.call();
        } else {
          onExpandedChanged?.call(next == SheetDetent.full);
        }
      },
    );
  }
}
