import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/reading_note.dart';
import 'package:anx_reader/models/selection_snapshot.dart';
import 'package:anx_reader/providers/ai_workspace.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:flutter/material.dart';

class _QuickIdeaTag {
  const _QuickIdeaTag(this.kind, this.icon, this.prefix);
  final ReadingNoteCaptureKind kind;
  final IconData icon;

  // Keep stored prefixes stable so existing drafts still recognize their tag.
  // The visible chip label is localized independently.
  final String prefix;

  String label(L10n l10n) => switch (kind) {
        ReadingNoteCaptureKind.keyPoint => l10n.notesKeyPoint,
        ReadingNoteCaptureKind.question => l10n.notesQuestion,
        ReadingNoteCaptureKind.disagree => l10n.notesDisagree,
        ReadingNoteCaptureKind.actionable => l10n.notesActionable,
        _ => l10n.notesLater,
      };
}

const List<_QuickIdeaTag> _quickIdeaTags = [
  _QuickIdeaTag(ReadingNoteCaptureKind.keyPoint, Icons.priority_high, '【重点】'),
  _QuickIdeaTag(ReadingNoteCaptureKind.question, Icons.help_outline, '【疑问】'),
  _QuickIdeaTag(
      ReadingNoteCaptureKind.disagree, Icons.balance_outlined, '【不同意】'),
  _QuickIdeaTag(ReadingNoteCaptureKind.actionable, Icons.task_alt, '【可实践】'),
  _QuickIdeaTag(ReadingNoteCaptureKind.later, Icons.inbox_outlined, '【稍后整理】'),
];

/// WeRead-inspired idea editor with quoted excerpt block, optional quick-capture
/// intent tags, and per-CFI draft retention.
class SelectionIdeaEditor extends StatefulWidget {
  const SelectionIdeaEditor({
    super.key,
    required this.controller,
    required this.target,
    required this.chapterTitle,
    required this.editorUnavailable,
    required this.onSave,
    this.onClearIdeaOnly,
    this.onDeleteHighlight,
  });

  final AiWorkspaceController controller;
  final SelectionSnapshot target;
  final String chapterTitle;
  final bool editorUnavailable;
  final VoidCallback onSave;
  final VoidCallback? onClearIdeaOnly;
  final VoidCallback? onDeleteHighlight;

  @override
  State<SelectionIdeaEditor> createState() => _SelectionIdeaEditorState();
}

class _SelectionIdeaEditorState extends State<SelectionIdeaEditor> {
  late final TextEditingController _textController;
  ReadingNoteCaptureKind? _selectedTag;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(
      text: widget.controller.selectionNoteDraft,
    );
    _syncSelectedTagFromText(_textController.text);
  }

  @override
  void didUpdateWidget(covariant SelectionIdeaEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    final externalDraft = widget.controller.selectionNoteDraft;
    if (oldWidget.target != widget.target ||
        (oldWidget.editorUnavailable &&
            !widget.editorUnavailable &&
            _textController.text.isEmpty &&
            externalDraft.isNotEmpty)) {
      _textController.text = externalDraft;
      _textController.selection = TextSelection.collapsed(
        offset: _textController.text.length,
      );
      _syncSelectedTagFromText(_textController.text);
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _syncSelectedTagFromText(String text) {
    final trimmed = text.trimLeft();
    ReadingNoteCaptureKind? matched;
    for (final tag in _quickIdeaTags) {
      if (trimmed.startsWith(tag.prefix)) {
        matched = tag.kind;
        break;
      }
    }
    _selectedTag = matched;
  }

  void _updateDraft(String value) {
    widget.controller.selectionNoteDraft = value;
    widget.controller.saveIdeaDraft(widget.target.cfi, value);
    _syncSelectedTagFromText(value);
    if (!widget.controller.sheetExpanded &&
        (value.length >= 140 || '\n'.allMatches(value).length >= 4)) {
      widget.controller.setSheetExpanded(true);
    }
  }

  void _toggleTag(_QuickIdeaTag tag) {
    var current = _textController.text;
    for (final item in _quickIdeaTags) {
      if (current.startsWith(item.prefix)) {
        current = current.substring(item.prefix.length).trimLeft();
        break;
      }
    }
    final nextText = _selectedTag == tag.kind
        ? current
        : '${tag.prefix}${current.isEmpty ? '' : ' $current'}';
    setState(() {
      _textController.text = nextText;
      _textController.selection = TextSelection.collapsed(
        offset: nextText.length,
      );
      _updateDraft(nextText);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = Prefs().eInkMode || tokens.isEInk;
    final minHeight = isEInk ? 56.0 : tokens.minTapTarget;
    final theme = Theme.of(context);
    final hasExistingAnnotation =
        widget.controller.selectionTargetAnnotationId != null;
    final hasExistingIdea = widget
            .controller.selectionEditingAnnotation?.readerNote
            ?.trim()
            .isNotEmpty ==
        true;

    if (widget.controller.selectionBusy) {
      return Center(child: Text(l.selectionSaving));
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Quoted excerpt card (WeRead quote style)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isEInk ? Colors.white : tokens.bgSubtle,
            borderRadius: BorderRadius.circular(
              isEInk ? 0 : tokens.innerCardRadius,
            ),
            border: Border.all(
              color: isEInk ? Colors.black : tokens.borderHairline,
              width: isEInk ? 1.2 : tokens.borderWidth,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 3,
                height: 44,
                decoration: BoxDecoration(
                  color: isEInk ? Colors.black : tokens.accentPrimary,
                  borderRadius: BorderRadius.circular(isEInk ? 0 : 2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.chapterTitle.isNotEmpty) ...[
                      Text(
                        widget.chapterTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: isEInk
                              ? Colors.black
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      widget.target.text,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Quick intent tags
        Text(
          l.selectionQuickTagTitle,
          style: theme.textTheme.labelMedium?.copyWith(
            color: isEInk ? Colors.black : theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tag in _quickIdeaTags)
              ChoiceChip(
                key: ValueKey('idea-tag-${tag.kind.name}'),
                showCheckmark: false,
                color: isEInk
                    ? WidgetStateProperty.resolveWith((states) =>
                        states.contains(WidgetState.selected)
                            ? Colors.black
                            : Colors.white)
                    : null,
                shape: isEInk
                    ? const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      )
                    : null,
                avatar: Icon(
                  tag.icon,
                  size: 16,
                  color: isEInk
                      ? (_selectedTag == tag.kind ? Colors.white : Colors.black)
                      : null,
                ),
                label: Text(tag.label(l)),
                labelStyle: isEInk
                    ? TextStyle(
                        color: _selectedTag == tag.kind
                            ? Colors.white
                            : Colors.black,
                        fontWeight: _selectedTag == tag.kind
                            ? FontWeight.w600
                            : FontWeight.w500,
                      )
                    : null,
                selected: _selectedTag == tag.kind,
                side: isEInk
                    ? const BorderSide(color: Colors.black, width: 1.2)
                    : null,
                onSelected: (_) => _toggleTag(tag),
              ),
          ],
        ),
        const SizedBox(height: 14),

        // Idea input field (autofocus stays false so existing selection tests &
        // reading context stay calm until the reader taps to type).
        TextFormField(
          key: ValueKey(
            'selection-note-${widget.target.sessionId}-${widget.target.revision}',
          ),
          controller: _textController,
          autofocus: false,
          minLines: 3,
          maxLines: null,
          onChanged: _updateDraft,
          decoration: InputDecoration(
            labelText: l.selectionWriteIdea,
            hintText: l.selectionNoteHint,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(
                isEInk ? 0 : tokens.innerCardRadius,
              ),
            ),
            enabledBorder: isEInk
                ? const OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: Colors.black, width: 1.2),
                  )
                : null,
            focusedBorder: isEInk
                ? const OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: Colors.black, width: 1.8),
                  )
                : null,
          ),
        ),
        const SizedBox(height: 16),

        Row(
          children: [
            if (hasExistingAnnotation &&
                hasExistingIdea &&
                widget.onClearIdeaOnly != null) ...[
              OutlinedButton(
                onPressed:
                    widget.editorUnavailable ? null : widget.onClearIdeaOnly,
                style: OutlinedButton.styleFrom(
                  minimumSize: Size(48, minHeight),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      isEInk ? 0 : tokens.innerCardRadius,
                    ),
                  ),
                  side: isEInk
                      ? const BorderSide(color: Colors.black, width: 1.2)
                      : null,
                ),
                child: Text(l.selectionDeleteIdeaOnly),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: FilledButton(
                onPressed: widget.editorUnavailable ? null : widget.onSave,
                style: FilledButton.styleFrom(
                  minimumSize: Size(48, minHeight),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      isEInk ? 0 : tokens.innerCardRadius,
                    ),
                  ),
                ),
                child: Text(l.commonSave),
              ),
            ),
          ],
        ),
        if (hasExistingAnnotation && widget.onDeleteHighlight != null) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed:
                widget.editorUnavailable ? null : widget.onDeleteHighlight,
            style: TextButton.styleFrom(
              minimumSize: Size(48, minHeight),
              foregroundColor: isEInk ? Colors.black : theme.colorScheme.error,
            ),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: Text(l.selectionDeleteHighlightAndIdea),
          ),
        ],
      ],
    );
  }
}
