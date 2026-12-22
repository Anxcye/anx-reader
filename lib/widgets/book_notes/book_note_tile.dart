import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/constants/note_annotations.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:anx_reader/utils/time_to_human.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:flutter/material.dart';

class BookNoteTile extends StatelessWidget {
  const BookNoteTile({
    super.key,
    required this.note,
    this.onTap,
    this.onLongPress,
    this.trailing,
    this.backgroundColor,
    this.margin = const EdgeInsets.only(bottom: 10),
  });

  final BookNote note;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;
  final Color? backgroundColor;
  final EdgeInsetsGeometry margin;

  IconData _resolveIcon() {
    final match = notesType.where((option) => option.type == note.type);
    if (match.isNotEmpty) {
      return match.first.icon;
    }
    return Icons.format_quote_rounded;
  }

  Color _resolveRailColor(BuildContext context, bool isEInk) {
    if (isEInk) return Colors.black;
    final parsed = int.tryParse('0xFF${note.color}');
    if (parsed != null) {
      final raw = Color(parsed);
      final hsl = HSLColor.fromColor(raw);
      if (hsl.lightness > 0.72) {
        return hsl.withLightness(0.54).toColor();
      }
      return raw;
    }
    return Theme.of(context).colorScheme.primary;
  }

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final secondary = appleSecondaryLabelColor(context);
    final railColor = _resolveRailColor(context, isEInk);
    final hasIdea =
        note.readerNote != null && note.readerNote!.trim().isNotEmpty;

    return GestureDetector(
      onSecondaryTap: onLongPress,
      child: AppleNoteSurfaceCard(
        margin: margin,
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        selected: backgroundColor != null,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(_resolveIcon(), size: 15, color: railColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    note.chapter.trim().isEmpty
                        ? L10n.of(context).notesReadingAnnotation
                        : note.chapter.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: secondary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  timeToHuman(note.createTime),
                  style: TextStyle(fontSize: 11.5, color: secondary),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 6),
                  trailing!,
                ],
              ],
            ),
            if (note.content.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.only(left: 10, top: 1, bottom: 1),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(
                      color: railColor,
                      width: isEInk ? 2.5 : 3,
                    ),
                  ),
                ),
                child: Text(
                  note.content.trim(),
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.5,
                    color: isEInk
                        ? Colors.black
                        : theme.colorScheme.onSurface.withValues(alpha: 0.92),
                  ),
                ),
              ),
            ],
            if (hasIdea) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: isEInk
                      ? Colors.white
                      : (theme.brightness == Brightness.dark
                          ? const Color(0xFF2C2C2E)
                          : const Color(0xFFF5F5F7)),
                  borderRadius: BorderRadius.circular(isEInk ? 0 : 8),
                  border:
                      isEInk ? Border.all(color: Colors.black, width: 1) : null,
                ),
                child: Text(
                  note.readerNote!.trim(),
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: isEInk
                        ? Colors.black
                        : theme.colorScheme.onSurface.withValues(alpha: 0.85),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
