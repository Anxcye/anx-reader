import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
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
    final index = segments.indexWhere((item) => selected.contains(item.value));
    final change = onSelectionChanged;
    if (enabled &&
        change != null &&
        !multiSelectionEnabled &&
        !emptySelectionAllowed &&
        style == null &&
        segments.length > 1 &&
        selected.length == 1 &&
        index >= 0) {
      return ReaderComponentTheme.ensure(
        context,
        ui.AnxSegments(
          selected: index,
          onChanged: (i) {
            if (i != index) change({segments[i].value});
          },
          options: [
            for (final (i, segment) in segments.indexed)
              (
                label: segment.label,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showSelectedIcon && i == index)
                      const ui.AnxLineIcon(ui.AnxGlyph.check, size: 16)
                    else if (segment.icon != null)
                      segment.icon!,
                    if ((showSelectedIcon && i == index) ||
                        segment.icon != null)
                      const SizedBox(width: 5),
                    Text(
                      segment.label,
                      style: segment.labelStyle,
                      maxLines: segment.maxLines ?? 1,
                      overflow: segment.overflow,
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }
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
      style: style,
    );
  }
}
