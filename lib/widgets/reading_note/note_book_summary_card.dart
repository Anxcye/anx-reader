import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/service/reading_note/reading_note_repository.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:flutter/material.dart';

/// Book-centric summary card for the "按书整理" (By Book) view on NotesPage.
class NoteBookSummaryCard extends StatelessWidget {
  const NoteBookSummaryCard({
    super.key,
    required this.summary,
    required this.onTap,
    this.selected = false,
  });

  final ReadingNoteBookSummary summary;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final secondary = appleSecondaryLabelColor(context);
    final timeText = formatNoteTimestamp(context, summary.latestUpdatedAt);

    return AppleNoteSurfaceCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      selected: selected,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            decoration: isEInk
                ? BoxDecoration(
                    border: Border.all(color: Colors.black, width: 1),
                  )
                : BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
            child: BookCover(
              book: summary.book,
              width: 58,
              height: 84,
              radius: isEInk ? 0 : 6,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        summary.book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: isEInk
                              ? Colors.black
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (timeText.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        timeText,
                        style: TextStyle(fontSize: 12, color: secondary),
                      ),
                    ],
                  ],
                ),
                if (summary.book.author.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    summary.book.author.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: secondary),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _StatBadge(
                      label: L10n.of(context)
                          .notesCount((summary.totalCount).toString()),
                      emphasized: true,
                    ),
                    if (summary.thoughtCount > 0)
                      _StatBadge(
                          label: L10n.of(context).notesThoughtCount(
                              (summary.thoughtCount).toString())),
                    if (summary.favoriteCount > 0)
                      _StatBadge(
                        label: L10n.of(context).notesFavoriteCount(
                            (summary.favoriteCount).toString()),
                        icon: Icons.star_rounded,
                      ),
                  ],
                ),
                if (summary.latestPreview.isNotEmpty) ...[
                  const SizedBox(height: 9),
                  Container(
                    padding: const EdgeInsets.only(left: 8),
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(
                          color: isEInk
                              ? Colors.black
                              : appleGroupedDividerColor(context),
                          width: isEInk ? 2 : 2.2,
                        ),
                      ),
                    ),
                    child: Text(
                      summary.latestPreview,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: isEInk
                            ? const Color(0xFF1A1A1A)
                            : theme.colorScheme.onSurface
                                .withValues(alpha: 0.78),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 4),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: secondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  const _StatBadge({
    required this.label,
    this.emphasized = false,
    this.icon,
  });

  final String label;
  final bool emphasized;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final Color bg;
    final Color fg;
    final Border? border;
    if (isEInk) {
      bg = emphasized ? Colors.black : Colors.white;
      fg = emphasized ? Colors.white : Colors.black;
      border = Border.all(color: Colors.black, width: 1);
    } else if (emphasized) {
      bg = theme.colorScheme.primary.withValues(alpha: isDark ? 0.2 : 0.11);
      fg = theme.colorScheme.primary;
      border = null;
    } else {
      bg = isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7);
      fg = appleSecondaryLabelColor(context);
      border = null;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(isEInk ? 0 : 6),
        border: border,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: emphasized ? FontWeight.w600 : FontWeight.w500,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
