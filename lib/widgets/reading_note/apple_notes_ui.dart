import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/reading_note.dart';
import 'package:anx_reader/service/notes/export_notes.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Shared Apple Inset Grouped + strict E-INK card container for the Notes
/// module.
class AppleNoteSurfaceCard extends StatelessWidget {
  const AppleNoteSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin = EdgeInsets.zero,
    this.onTap,
    this.onLongPress,
    this.selected = false,
    this.borderRadius = 14,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selected;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(isEInk ? 0 : borderRadius);

    final Color bgColor;
    final Border border;
    if (isEInk) {
      bgColor = Colors.white;
      border = Border.all(
        color: Colors.black,
        width: selected ? 2.4 : 1.3,
      );
    } else if (selected) {
      bgColor = theme.colorScheme.primary.withValues(
        alpha: isDark ? 0.16 : 0.08,
      );
      border = Border.all(
        color: theme.colorScheme.primary.withValues(alpha: 0.7),
        width: 1.4,
      );
    } else {
      bgColor = appleGroupedCardColor(context);
      border = Border.all(
        color: isDark
            ? const Color(0xFF2C2C2E)
            : Colors.black.withValues(alpha: 0.05),
        width: 0.8,
      );
    }

    final box = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: radius,
        border: border,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: onTap != null || onLongPress != null
            ? InkWell(
                onTap: onTap,
                onLongPress: onLongPress,
                splashFactory: isEInk ? NoSplash.splashFactory : null,
                highlightColor:
                    isEInk ? Colors.black.withValues(alpha: 0.06) : null,
                child: Padding(padding: padding, child: child),
              )
            : Padding(padding: padding, child: child),
      ),
    );
    return box;
  }
}

/// Apple-style segmented control with strict monochrome print fallback in
/// E-INK mode (black fill + white label for the active segment, sharp corners).
class AppleNotesSegmentedControl<T> extends StatelessWidget {
  const AppleNotesSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  final List<(T value, String label)> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (isEInk) {
      return Container(
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Colors.black, width: 1.5),
        ),
        child: Row(
          children: [
            for (var i = 0; i < segments.length; i++) ...[
              if (i > 0) Container(width: 1.2, color: Colors.black),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(segments[i].$1),
                  child: Container(
                    alignment: Alignment.center,
                    color: segments[i].$1 == selected
                        ? Colors.black
                        : Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      segments[i].$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: segments[i].$1 == selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: segments[i].$1 == selected
                            ? Colors.white
                            : Colors.black,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final trackColor =
        isDark ? const Color(0xFF2C2C2E) : const Color(0xFFE5E5EA);
    final thumbColor = isDark ? const Color(0xFF48484A) : Colors.white;

    return Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          for (final segment in segments)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(segment.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: segment.$1 == selected
                        ? thumbColor
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(7.5),
                    boxShadow: segment.$1 == selected && !isDark
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 3,
                              offset: const Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    segment.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: segment.$1 == selected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: segment.$1 == selected
                          ? theme.colorScheme.onSurface
                          : appleSecondaryLabelColor(context),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Compact pill chip for horizontal filter strips and tag lists.
class AppleNotesFilterPill extends StatelessWidget {
  const AppleNotesFilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.trailingIcon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final Color bgColor;
    final Color fgColor;
    final Border border;
    if (isEInk) {
      bgColor = selected ? Colors.black : Colors.white;
      fgColor = selected ? Colors.white : Colors.black;
      border = Border.all(color: Colors.black, width: 1.2);
    } else if (selected) {
      bgColor = theme.colorScheme.primary.withValues(
        alpha: isDark ? 0.24 : 0.14,
      );
      fgColor = theme.colorScheme.primary;
      border = Border.all(
        color: theme.colorScheme.primary.withValues(alpha: 0.35),
        width: 1,
      );
    } else {
      bgColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;
      fgColor = theme.colorScheme.onSurface.withValues(alpha: 0.82);
      border = Border.all(
        color: isDark
            ? const Color(0xFF38383A)
            : Colors.black.withValues(alpha: 0.08),
        width: 0.8,
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: isEInk ? 40 : 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(isEInk ? 0 : 18),
          border: border,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: fgColor),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: fgColor,
              ),
            ),
            if (trailingIcon != null) ...[
              const SizedBox(width: 2),
              Icon(trailingIcon, size: 15, color: fgColor),
            ],
          ],
        ),
      ),
    );
  }
}

/// Static E-INK friendly loading view (never shows a rotating spinner in E-INK).
class AppleNotesLoadingView extends StatelessWidget {
  const AppleNotesLoadingView({
    super.key,
    this.label,
  });

  final String? label;

  @override
  Widget build(BuildContext context) {
    final loadingLabel = label ?? L10n.of(context).notesLoadingGeneric;
    final isEInk = isSettingsEInkMode(context);
    if (isEInk) {
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Colors.black, width: 1.5),
          ),
          child: Text(
            loadingLabel,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: Colors.black,
            ),
          ),
        ),
      );
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CupertinoActivityIndicator(radius: 12),
          const SizedBox(height: 10),
          Text(
            loadingLabel,
            style: TextStyle(
              fontSize: 13.5,
              color: appleSecondaryLabelColor(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// Clean Apple-style empty state for Notes lists.
class AppleNotesEmptyState extends StatelessWidget {
  const AppleNotesEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final secondary = appleSecondaryLabelColor(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 44,
              color: isEInk ? Colors.black : secondary.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: isEInk
                    ? Colors.black
                    : Theme.of(context).colorScheme.onSurface,
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: secondary,
                ),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 16),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Unified Apple + E-INK modal export sheet for book notes, selected notes, or
/// a single reading note.
Future<void> showNotesExportSheet({
  required BuildContext context,
  required Book book,
  required List<ReadingNoteListItem> items,
  String? title,
}) async {
  if (items.isEmpty) return;
  final isEInk = isSettingsEInkMode(context);
  var mergeChapters = items.length > 1;

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor:
        isEInk ? Colors.white : appleGroupedBackgroundColor(context),
    shape: isEInk
        ? const RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
            side: BorderSide(color: Colors.black, width: 1.5),
          )
        : const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
    builder: (sheetContext) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        Future<void> runExport(ExportType type) async {
          Navigator.pop(ctx);
          await exportReadingNoteItems(
            book,
            items,
            type,
            mergeChapterHeadings: mergeChapters,
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isEInk)
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: appleGroupedDividerColor(ctx),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title ?? L10n.of(context).notesExportTitle,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: isEInk
                              ? Colors.black
                              : Theme.of(ctx).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        L10n.of(context).notesExportSummary(
                            (book.title).toString(), (items.length).toString()),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: appleSecondaryLabelColor(ctx),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (items.length > 1) ...[
                  AppleNoteSurfaceCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            L10n.of(context).notesMergeChapters,
                            style: TextStyle(
                              fontSize: 15,
                              color: isEInk
                                  ? Colors.black
                                  : Theme.of(ctx).colorScheme.onSurface,
                            ),
                          ),
                        ),
                        Switch.adaptive(
                          value: mergeChapters,
                          onChanged: (value) =>
                              setSheetState(() => mergeChapters = value),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                AppleNoteSurfaceCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ExportOptionTile(
                        icon: Icons.copy_rounded,
                        title: L10n.of(context).notesCopyClipboard,
                        subtitle: L10n.of(context).notesCopyHint,
                        onTap: () => runExport(ExportType.copy),
                      ),
                      Divider(
                        height: 0.5,
                        thickness: isEInk ? 1 : 0.5,
                        indent: 48,
                        color: appleGroupedDividerColor(ctx),
                      ),
                      _ExportOptionTile(
                        icon: Icons.description_outlined,
                        title: L10n.of(context).notesExportMarkdown,
                        subtitle: L10n.of(context).notesMarkdownHint,
                        onTap: () => runExport(ExportType.md),
                      ),
                      Divider(
                        height: 0.5,
                        thickness: isEInk ? 1 : 0.5,
                        indent: 48,
                        color: appleGroupedDividerColor(ctx),
                      ),
                      _ExportOptionTile(
                        icon: Icons.notes_rounded,
                        title: L10n.of(context).notesExportText,
                        subtitle: L10n.of(context).notesTextHint,
                        onTap: () => runExport(ExportType.txt),
                      ),
                      Divider(
                        height: 0.5,
                        thickness: isEInk ? 1 : 0.5,
                        indent: 48,
                        color: appleGroupedDividerColor(ctx),
                      ),
                      _ExportOptionTile(
                        icon: Icons.table_chart_outlined,
                        title: L10n.of(context).notesExportCsv,
                        subtitle: L10n.of(context).notesCsvHint,
                        onTap: () => runExport(ExportType.csv),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _ExportOptionTile extends StatelessWidget {
  const _ExportOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    return InkWell(
      onTap: onTap,
      splashFactory: isEInk ? NoSplash.splashFactory : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(
              icon,
              size: 21,
              color:
                  isEInk ? Colors.black : Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: isEInk
                          ? Colors.black
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: appleSecondaryLabelColor(context),
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: appleSecondaryLabelColor(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// Resolves the vertical quote accent rail color for a reading note item.
Color noteQuoteRailColor(BuildContext context, ReadingNoteListItem item) {
  if (isSettingsEInkMode(context)) return Colors.black;
  final hex = item.legacyAnnotation?.color ?? '';
  if (hex.length == 6) {
    final parsed = int.tryParse('0xFF$hex');
    if (parsed != null) {
      final raw = Color(parsed);
      // Darken very pale pastel yellows slightly so the rail remains visible on white cards.
      final hsl = HSLColor.fromColor(raw);
      if (hsl.lightness > 0.72) {
        return hsl.withLightness(0.54).toColor();
      }
      return raw;
    }
  }
  return switch (item.document?.note.captureKind) {
    ReadingNoteCaptureKind.keyPoint => const Color(0xFFFF9500),
    ReadingNoteCaptureKind.question => const Color(0xFF5856D6),
    ReadingNoteCaptureKind.disagree => const Color(0xFFFF3B30),
    ReadingNoteCaptureKind.actionable => const Color(0xFF34C759),
    ReadingNoteCaptureKind.later => const Color(0xFF8E8E93),
    _ => Theme.of(context).colorScheme.primary,
  };
}

/// Human-friendly compact timestamp for note cards and book summaries.
String formatNoteTimestamp(BuildContext context, int millisecondsSinceEpoch) {
  if (millisecondsSinceEpoch <= 0) return '';
  final dt = DateTime.fromMillisecondsSinceEpoch(millisecondsSinceEpoch);
  final now = DateTime.now();
  final diff = now.difference(dt);
  if (diff.inMinutes < 1) return L10n.of(context).notesJustNow;
  if (diff.inMinutes < 60 && !diff.isNegative)
    return L10n.of(context).notesMinutesAgo((diff.inMinutes).toString());
  if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return L10n.of(context).notesTodayTime((h).toString(), (m).toString());
  }
  if (dt.year == now.year) {
    return L10n.of(context)
        .notesMonthDay((dt.month).toString(), (dt.day).toString());
  }
  return '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';
}

IconData readingNoteCaptureIcon(ReadingNoteCaptureKind? kind) => switch (kind) {
      ReadingNoteCaptureKind.keyPoint => Icons.bolt_rounded,
      ReadingNoteCaptureKind.question => Icons.help_outline_rounded,
      ReadingNoteCaptureKind.disagree => Icons.balance_outlined,
      ReadingNoteCaptureKind.actionable => Icons.task_alt_rounded,
      ReadingNoteCaptureKind.later => Icons.inbox_outlined,
      ReadingNoteCaptureKind.manual => Icons.edit_note_rounded,
      _ => Icons.format_quote_rounded,
    };

String readingNoteCaptureLabel(
        BuildContext context, ReadingNoteCaptureKind? kind) =>
    switch (kind) {
      ReadingNoteCaptureKind.keyPoint => L10n.of(context).notesKeyPoint,
      ReadingNoteCaptureKind.question => L10n.of(context).notesQuestion,
      ReadingNoteCaptureKind.disagree => L10n.of(context).notesDisagree,
      ReadingNoteCaptureKind.actionable => L10n.of(context).notesActionable,
      ReadingNoteCaptureKind.later => L10n.of(context).notesLater,
      ReadingNoteCaptureKind.manual => L10n.of(context).notesManual,
      _ => L10n.of(context).notesHighlight,
    };
