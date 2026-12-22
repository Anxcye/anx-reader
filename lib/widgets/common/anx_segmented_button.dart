import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:flutter/material.dart';

/// Defines a single segment item used by [AnxSegmentedButton].
class SegmentButtonItem<T> {
  const SegmentButtonItem({
    required this.value,
    required this.label,
    this.icon,
    this.labelStyle,
    this.maxLines,
    this.overflow,
  });

  final T value;
  final String label;
  final Widget? icon;
  final TextStyle? labelStyle;
  final int? maxLines;
  final TextOverflow? overflow;
}

/// A thin wrapper around [SegmentedButton] that accepts [SegmentButtonItem]
/// definitions to keep segment construction consistent across the app.
class AnxSegmentedButton<T> extends StatelessWidget {
  const AnxSegmentedButton({
    super.key,
    required this.segments,
    required this.selected,
    this.onSelectionChanged,
    this.multiSelectionEnabled = false,
    this.emptySelectionAllowed = false,
    this.showSelectedIcon = true,
    this.enabled = true,
    this.style,
  });

  final List<SegmentButtonItem<T>> segments;
  final Set<T> selected;
  final ValueChanged<Set<T>>? onSelectionChanged;
  final bool multiSelectionEnabled;
  final bool emptySelectionAllowed;
  final bool showSelectedIcon;
  final ButtonStyle? style;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final isEInk = Prefs().eInkMode || AnxEditorialTokens.of(context).isEInk;
    final ButtonStyle? effectiveStyle = isEInk
        ? ButtonStyle(
            shape: const WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.zero),
            ),
            side: const WidgetStatePropertyAll(
              BorderSide(color: Colors.black, width: 1.5),
            ),
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? Colors.black
                  : Colors.white,
            ),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? Colors.white
                  : Colors.black,
            ),
          ).merge(style)
        : style;

    return SegmentedButton<T>(
      segments: segments
          .map(
            (segment) => ButtonSegment<T>(
              enabled: enabled,
              value: segment.value,
              label: Text(
                segment.label,
                softWrap: false,
                style: segment.labelStyle,
                maxLines: segment.maxLines ?? 1,
                overflow: segment.overflow ?? TextOverflow.fade,
              ),
              icon: segment.icon,
            ),
          )
          .toList(),
      selected: selected,
      onSelectionChanged: onSelectionChanged,
      multiSelectionEnabled: multiSelectionEnabled,
      emptySelectionAllowed: emptySelectionAllowed,
      showSelectedIcon: showSelectedIcon,
      style: effectiveStyle,
    );
  }
}
