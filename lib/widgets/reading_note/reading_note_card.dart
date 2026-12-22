import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/reading_note.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:flutter/material.dart';

/// Unified Apple + E-INK note card used across "全部笔记" and "单书工作台".
class ReadingNoteCard extends StatelessWidget {
  const ReadingNoteCard({
    super.key,
    required this.item,
    required this.onTap,
    this.onLongPress,
    this.onToggleFavorite,
    this.onJumpToSource,
    this.onShareExcerpt,
    this.onExport,
    this.onTrash,
    this.showBookTitle = true,
    this.selected = false,
    this.selectionMode = false,
    this.checked = false,
  });

  final ReadingNoteListItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onToggleFavorite;
  final VoidCallback? onJumpToSource;
  final VoidCallback? onShareExcerpt;
  final VoidCallback? onExport;
  final VoidCallback? onTrash;
  final bool showBookTitle;
  final bool selected;
  final bool selectionMode;
  final bool checked;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final secondary = appleSecondaryLabelColor(context);
    final doc = item.document;
    final isFavorite = doc?.note.isFavorite == true;
    final hasAiBlocks =
        doc?.blocks.any((block) => block.type == ReadingNoteBlockType.ai) ==
            true;
    final tags = doc?.tags ?? const <ReadingNoteTag>[];
    final railColor = noteQuoteRailColor(context, item);
    final timeText = formatNoteTimestamp(context, item.updatedAt);

    final metaParts = <String>[
      if (showBookTitle && item.book.title.trim().isNotEmpty)
        item.book.title.trim(),
      if (item.chapter.trim().isNotEmpty) item.chapter.trim(),
    ];
    final metaLabel = metaParts.join(' · ');

    final hasMenuActions = onJumpToSource != null ||
        onShareExcerpt != null ||
        onExport != null ||
        onTrash != null;
    final isBookmark = item.legacyAnnotation?.type == 'bookmark' ||
        (item.title.trim().isEmpty &&
            item.quote.trim().isEmpty &&
            item.body.trim().isEmpty);

    return AppleNoteSurfaceCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      selected: selected || (selectionMode && checked),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (selectionMode) ...[
                Icon(
                  checked
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 20,
                  color: isEInk
                      ? Colors.black
                      : (checked ? theme.colorScheme.primary : secondary),
                ),
                const SizedBox(width: 8),
              ] else ...[
                Icon(
                  isBookmark
                      ? Icons.bookmark_rounded
                      : readingNoteCaptureIcon(doc?.note.captureKind),
                  size: 15,
                  color: isEInk ? Colors.black : railColor,
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  metaLabel.isEmpty
                      ? L10n.of(context).notesReadingNote
                      : metaLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: secondary,
                  ),
                ),
              ),
              if (timeText.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  timeText,
                  style: TextStyle(fontSize: 11.5, color: secondary),
                ),
              ],
              if (!selectionMode && onToggleFavorite != null) ...[
                const SizedBox(width: 4),
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  splashFactory: isEInk ? NoSplash.splashFactory : null,
                  onTap: onToggleFavorite,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      isFavorite
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      size: 18,
                      color: isEInk
                          ? Colors.black
                          : (isFavorite ? const Color(0xFFFF9500) : secondary),
                    ),
                  ),
                ),
              ],
              if (!selectionMode && hasMenuActions)
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  iconSize: 18,
                  tooltip: L10n.of(context).notesMoreActions,
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    size: 18,
                    color: secondary,
                  ),
                  onSelected: (value) {
                    switch (value) {
                      case 'source':
                        onJumpToSource?.call();
                        break;
                      case 'share':
                        onShareExcerpt?.call();
                        break;
                      case 'export':
                        onExport?.call();
                        break;
                      case 'trash':
                        onTrash?.call();
                        break;
                    }
                  },
                  itemBuilder: (ctx) => [
                    if (onJumpToSource != null &&
                        (item.cfi?.isNotEmpty ?? false))
                      PopupMenuItem(
                        value: 'source',
                        child: Row(
                          children: [
                            Icon(Icons.menu_book_outlined, size: 18),
                            SizedBox(width: 10),
                            Text(L10n.of(context).notesBackToSource),
                          ],
                        ),
                      ),
                    if (onShareExcerpt != null &&
                        (item.quote.trim().isNotEmpty ||
                            item.body.trim().isNotEmpty))
                      PopupMenuItem(
                        value: 'share',
                        child: Row(
                          children: [
                            Icon(Icons.ios_share_rounded, size: 18),
                            SizedBox(width: 10),
                            Text(L10n.of(context).notesShareExcerpt),
                          ],
                        ),
                      ),
                    if (onExport != null)
                      PopupMenuItem(
                        value: 'export',
                        child: Row(
                          children: [
                            Icon(Icons.download_outlined, size: 18),
                            SizedBox(width: 10),
                            Text(L10n.of(context).notesCopyExportSingle),
                          ],
                        ),
                      ),
                    if (onTrash != null)
                      PopupMenuItem(
                        value: 'trash',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline_rounded, size: 18),
                            SizedBox(width: 10),
                            Text(L10n.of(context).notesMoveTrashAction),
                          ],
                        ),
                      ),
                  ],
                ),
            ],
          ),
          if (isBookmark) ...[
            const SizedBox(height: 6),
            Text(
              item.chapter.trim().isNotEmpty
                  ? L10n.of(context)
                      .notesBookmarkChapter((item.chapter.trim()).toString())
                  : L10n.of(context).notesBookmarkLocation,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                color: isEInk
                    ? const Color(0xFF222222)
                    : theme.colorScheme.onSurface.withValues(alpha: 0.72),
              ),
            ),
          ],
          if (item.title.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              item.title.trim(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                color: isEInk ? Colors.black : theme.colorScheme.onSurface,
              ),
            ),
          ],
          if (item.quote.trim().isNotEmpty) ...[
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
                item.quote.trim(),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.5,
                  color: isEInk
                      ? Colors.black
                      : theme.colorScheme.onSurface.withValues(alpha: 0.9),
                ),
              ),
            ),
          ],
          if (item.body.trim().isNotEmpty) ...[
            const SizedBox(height: 9),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
                item.body.trim(),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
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
          if (tags.isNotEmpty || hasAiBlocks) ...[
            const SizedBox(height: 9),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (hasAiBlocks)
                  _MetaPill(
                    label: L10n.of(context).notesAiOrganized,
                    icon: Icons.auto_awesome_outlined,
                    highlighted: true,
                  ),
                for (final tag in tags.take(4))
                  _MetaPill(label: '#${tag.name}'),
                if (tags.length > 4) _MetaPill(label: '+${tags.length - 4}'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.label,
    this.icon,
    this.highlighted = false,
  });

  final String label;
  final IconData? icon;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final Color bg;
    final Color fg;
    final Border? border;
    if (isEInk) {
      bg = highlighted ? Colors.black : Colors.white;
      fg = highlighted ? Colors.white : Colors.black;
      border = Border.all(color: Colors.black, width: 1);
    } else if (highlighted) {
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
            Icon(icon, size: 11.5, color: fg),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: highlighted ? FontWeight.w600 : FontWeight.w500,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
