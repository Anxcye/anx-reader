import 'package:anx_reader/l10n/generated/L10n.dart';
import 'dart:async';

import 'package:anx_reader/config/feature_flags.dart';
import 'package:anx_reader/models/reading_memory.dart';
import 'package:anx_reader/models/reading_note.dart';
import 'package:anx_reader/providers/reading_memory.dart';
import 'package:anx_reader/providers/reading_note_workspace.dart';
import 'package:anx_reader/service/book.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/book_share/excerpt_share_service.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Card-based Apple + E-INK reading note editor & reader detail view.
///
/// Preserves the public `ReadingNoteDetail({super.key, required this.item})`
/// contract used by both [NotesPage] and [ReadingPage].
class ReadingNoteDetail extends ConsumerStatefulWidget {
  const ReadingNoteDetail({
    super.key,
    required this.item,
    this.onDeleted,
  });

  final ReadingNoteListItem item;
  final VoidCallback? onDeleted;

  @override
  ConsumerState<ReadingNoteDetail> createState() => _ReadingNoteDetailState();
}

class _ReadingNoteDetailState extends ConsumerState<ReadingNoteDetail>
    with WidgetsBindingObserver {
  final _title = TextEditingController();
  final _body = TextEditingController();
  ReadingNoteDocument? _document;
  List<String> _tags = const [];
  ReadingNoteStatus _status = ReadingNoteStatus.active;
  bool _favorite = false;
  Timer? _autosave;
  bool _dirty = false;
  bool _saving = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load(widget.item);
  }

  @override
  void didUpdateWidget(covariant ReadingNoteDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.identity != widget.item.identity) {
      unawaited(_flush(recordRevision: true));
      _load(widget.item);
    }
  }

  void _load(ReadingNoteListItem item) {
    _autosave?.cancel();
    _document = item.document;
    _title.text = item.title;
    _body.text = item.body;
    _tags = item.document?.tags.map((tag) => tag.name).toList() ?? <String>[];
    _status = item.document?.note.status ?? ReadingNoteStatus.active;
    _favorite = item.document?.note.isFavorite ?? false;
    _dirty = false;
    _saving = false;
    _failed = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      unawaited(_flush());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autosave?.cancel();
    if (_dirty) unawaited(_flush(recordRevision: true));
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _changed() {
    _dirty = true;
    _autosave?.cancel();
    _autosave = Timer(const Duration(milliseconds: 650), () => _flush());
    if (mounted) setState(() {});
  }

  Future<void> _ensureDocument() async {
    if (_document != null) return;
    final controller = ref.read(readingNoteWorkspaceProvider.notifier);
    _document = await controller.ensureDocument(widget.item);
    _status = _document!.note.status;
    _favorite = _document!.note.isFavorite;
    if (_tags.isEmpty) {
      _tags = _document!.tags.map((tag) => tag.name).toList();
    }
  }

  Future<void> _flush({bool recordRevision = false}) async {
    _autosave?.cancel();
    if (!_dirty && !recordRevision) return;
    final controller = ref.read(readingNoteWorkspaceProvider.notifier);
    if (mounted) {
      setState(() {
        _saving = true;
        _failed = false;
      });
    }
    try {
      await _ensureDocument();
      _document = await controller.save(
        document: _document!,
        title: _title.text,
        body: _body.text,
        status: _status,
        favorite: _favorite,
        tags: _tags,
        recordRevision: recordRevision,
      );
      _dirty = false;
      if (mounted) setState(() => _saving = false);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  ReadingNoteListItem get _currentListItem {
    if (_document != null) {
      return ReadingNoteListItem(document: _document, book: widget.item.book);
    }
    return widget.item;
  }

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final secondary = appleSecondaryLabelColor(context);
    final note = _document?.note;
    final source = _document?.sources.firstOrNull;
    final quote = _document?.quote ?? widget.item.quote;
    final aiBlocks = _document?.blocks
            .where((block) => block.type == ReadingNoteBlockType.ai)
            .toList() ??
        const <ReadingNoteBlock>[];
    final railColor = noteQuoteRailColor(context, widget.item);
    final isTrashed = _status == ReadingNoteStatus.trashed;
    final canJumpToSource = !widget.item.book.isDeleted &&
        source?.isAvailable != false &&
        ((source?.cfi ?? widget.item.cfi)?.isNotEmpty ?? false);

    return ColoredBox(
      color: appleGroupedBackgroundColor(context),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                // 1. Source Quote Card
                AppleNoteSurfaceCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            decoration: isEInk
                                ? BoxDecoration(
                                    border: Border.all(
                                        color: Colors.black, width: 1),
                                  )
                                : null,
                            child: BookCover(
                              book: widget.item.book,
                              width: 34,
                              height: 48,
                              radius: isEInk ? 0 : 4,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.item.book.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: isEInk
                                        ? Colors.black
                                        : theme.colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.item.chapter.isEmpty
                                      ? readingNoteCaptureLabel(
                                          context, note?.captureKind)
                                      : widget.item.chapter,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: secondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (widget.item.updatedAt > 0)
                            Text(
                              formatNoteTimestamp(
                                  context, widget.item.updatedAt),
                              style: TextStyle(fontSize: 12, color: secondary),
                            ),
                        ],
                      ),
                      if (quote.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.only(
                              left: 12, top: 2, bottom: 2),
                          decoration: BoxDecoration(
                            border: Border(
                              left: BorderSide(
                                color: railColor,
                                width: isEInk ? 2.5 : 3.2,
                              ),
                            ),
                          ),
                          child: SelectableText(
                            quote.trim(),
                            style: TextStyle(
                              fontSize: 15.5,
                              height: 1.6,
                              color: isEInk
                                  ? Colors.black
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Divider(
                        height: 1,
                        thickness: isEInk ? 1 : 0.6,
                        color: appleGroupedDividerColor(context),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _InlineCardAction(
                              icon: Icons.menu_book_outlined,
                              label: canJumpToSource
                                  ? L10n.of(context).notesBackToSource
                                  : L10n.of(context).notesSourceUnavailable,
                              enabled: canJumpToSource,
                              onTap: () => _goToSource(source),
                            ),
                          ),
                          Container(
                            width: isEInk ? 1 : 0.6,
                            height: 20,
                            color: appleGroupedDividerColor(context),
                          ),
                          Expanded(
                            child: _InlineCardAction(
                              icon: Icons.ios_share_rounded,
                              label: L10n.of(context).notesGenerateExcerpt,
                              enabled: quote.trim().isNotEmpty ||
                                  _body.text.trim().isNotEmpty,
                              onTap: _shareExcerpt,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // 2. User Note & Thought Card
                AppleNoteSurfaceCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.edit_note_rounded,
                            size: 18,
                            color: isEInk
                                ? Colors.black
                                : theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            L10n.of(context).notesMyThoughts,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: secondary,
                            ),
                          ),
                          const Spacer(),
                          _buildSaveStatusBadge(context),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _title,
                        onChanged: (_) => _changed(),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: isEInk
                              ? Colors.black
                              : theme.colorScheme.onSurface,
                        ),
                        decoration: InputDecoration(
                          hintText: L10n.of(context).notesTitleHint,
                          hintStyle: TextStyle(
                            fontWeight: FontWeight.w500,
                            color: secondary.withValues(alpha: 0.7),
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 4),
                        ),
                      ),
                      Divider(
                        height: 14,
                        thickness: isEInk ? 1 : 0.6,
                        color: appleGroupedDividerColor(context),
                      ),
                      TextField(
                        controller: _body,
                        onChanged: (_) => _changed(),
                        minLines: 5,
                        maxLines: null,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.6,
                          color: isEInk
                              ? Colors.black
                              : theme.colorScheme.onSurface,
                        ),
                        decoration: InputDecoration(
                          hintText: L10n.of(context).notesBodyHint,
                          hintStyle: TextStyle(
                            color: secondary.withValues(alpha: 0.7),
                          ),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // 3. Tags & Status Card
                AppleNoteSurfaceCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.sell_outlined,
                            size: 16,
                            color: secondary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            L10n.of(context).notesTags,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: secondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final tag in _tags)
                            _RemovableTagChip(
                              label: tag,
                              onRemove: () => _removeTag(tag),
                            ),
                          AppleNotesFilterPill(
                            label: L10n.of(context).notesAddTag,
                            icon: Icons.add_rounded,
                            selected: false,
                            onTap: _openAddTagSheet,
                          ),
                        ],
                      ),
                      if (!isTrashed) ...[
                        const SizedBox(height: 16),
                        Divider(
                          height: 1,
                          thickness: isEInk ? 1 : 0.6,
                          color: appleGroupedDividerColor(context),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          L10n.of(context).notesOrganizationStatus,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: secondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        AppleNotesSegmentedControl<ReadingNoteStatus>(
                          segments: [
                            (
                              ReadingNoteStatus.inbox,
                              L10n.of(context).notesInbox
                            ),
                            (
                              ReadingNoteStatus.active,
                              L10n.of(context).notesActive
                            ),
                            (
                              ReadingNoteStatus.archived,
                              L10n.of(context).notesArchived
                            ),
                          ],
                          selected: _status,
                          onChanged: _setStatus,
                        ),
                      ],
                    ],
                  ),
                ),

                // 4. AI Organized Blocks (only when present)
                if (aiBlocks.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  for (final block in aiBlocks) _aiBlockCard(block),
                ],

                // 5. Active Reading Coach links (secondary, only when enabled)
                if (FeatureFlags.readingCoach) ...[
                  const SizedBox(height: 14),
                  AppleNoteSurfaceCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.auto_awesome_outlined,
                              size: 16,
                              color: secondary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              L10n.of(context).notesReadingLinks,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: secondary,
                              ),
                            ),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: _openKnowledgeCardFlow,
                              icon: const Icon(Icons.style_outlined, size: 16),
                              label: Text(L10n.of(context).notesGenerateCard),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ],
                        ),
                        if ((_document?.sources ?? const []).isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final relation in _document!.sources)
                                AppleNotesFilterPill(
                                  label: _sourceLabel(relation.type),
                                  selected: false,
                                  onTap: () => _goToSource(relation),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 6. Pinned Bottom Action Bar
          _buildBottomActionBar(context, isTrashed),
        ],
      ),
    );
  }

  Widget _buildSaveStatusBadge(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final secondary = appleSecondaryLabelColor(context);
    if (_failed) {
      return GestureDetector(
        onTap: () => _flush(recordRevision: true),
        child: Text(
          L10n.of(context).notesSaveFailedRetry,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: isEInk ? Colors.black : Theme.of(context).colorScheme.error,
            decoration: isEInk ? TextDecoration.underline : null,
          ),
        ),
      );
    }
    if (_saving) {
      return Text(
        L10n.of(context).notesSaving,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: isEInk ? Colors.black : secondary,
        ),
      );
    }
    if (_dirty) {
      return GestureDetector(
        onTap: () => _flush(recordRevision: true),
        child: Text(
          L10n.of(context).notesFinishSaving,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color:
                isEInk ? Colors.black : Theme.of(context).colorScheme.primary,
          ),
        ),
      );
    }
    return Text(
      L10n.of(context).notesSaved,
      style: TextStyle(fontSize: 12.5, color: secondary),
    );
  }

  Widget _buildBottomActionBar(BuildContext context, bool isTrashed) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final barBg = isEInk ? Colors.white : appleGroupedCardColor(context);
    final dividerColor = appleGroupedDividerColor(context);

    return Container(
      decoration: BoxDecoration(
        color: barBg,
        border: Border(
          top: BorderSide(
            color: isEInk ? Colors.black : dividerColor,
            width: isEInk ? 1.5 : 0.6,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: isTrashed
              ? Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: isEInk ? 48 : 44,
                        child: OutlinedButton.icon(
                          onPressed: _restoreNote,
                          icon: const Icon(Icons.restore_rounded, size: 18),
                          label: Text(L10n.of(context).notesRestore),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: isEInk ? 48 : 44,
                        child: FilledButton.icon(
                          style: isEInk
                              ? FilledButton.styleFrom(
                                  backgroundColor: Colors.black,
                                  foregroundColor: Colors.white,
                                  shape: const RoundedRectangleBorder(),
                                )
                              : FilledButton.styleFrom(
                                  backgroundColor: theme.colorScheme.error,
                                  foregroundColor: theme.colorScheme.onError,
                                ),
                          onPressed: _confirmDeletePermanently,
                          icon: const Icon(Icons.delete_forever_rounded,
                              size: 18),
                          label: Text(L10n.of(context).notesDeletePermanently),
                        ),
                      ),
                    ),
                  ],
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _BottomBarButton(
                      icon: Icons.ios_share_rounded,
                      label: L10n.of(context).notesShareImage,
                      onTap: _shareExcerpt,
                    ),
                    _BottomBarButton(
                      icon: Icons.download_outlined,
                      label: L10n.of(context).notesExport,
                      onTap: _exportNote,
                    ),
                    _BottomBarButton(
                      icon: _favorite
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      label: _favorite
                          ? L10n.of(context).notesFavorited
                          : L10n.of(context).notesFavorites,
                      active: _favorite,
                      activeColor:
                          isEInk ? Colors.black : const Color(0xFFFF9500),
                      onTap: _toggleFavorite,
                    ),
                    _BottomBarButton(
                      icon: Icons.delete_outline_rounded,
                      label: L10n.of(context).notesTrash,
                      onTap: _trashNote,
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _aiBlockCard(ReadingNoteBlock block) {
    final isEInk = isSettingsEInkMode(context);
    final secondary = appleSecondaryLabelColor(context);
    final provider = block.metadata['providerId']?.toString() ?? '';
    final model = block.metadata['model']?.toString() ?? '';
    final provenance =
        [provider, model].where((value) => value.isNotEmpty).join(' · ');

    return AppleNoteSurfaceCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                size: 16,
                color: isEInk
                    ? Colors.black
                    : Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  provenance.isEmpty
                      ? L10n.of(context).notesAiOrganize
                      : L10n.of(context)
                          .notesAiProvenance((provenance).toString()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: secondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SelectableText(
            block.content,
            style: TextStyle(
              fontSize: 14.5,
              height: 1.55,
              color: isEInk
                  ? Colors.black
                  : Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppleNotesFilterPill(
                label: L10n.of(context).notesCopyToEdit,
                icon: Icons.copy_outlined,
                selected: false,
                onTap: () => _copyAiBlock(block),
              ),
              AppleNotesFilterPill(
                label: L10n.of(context).notesConvertThought,
                icon: Icons.edit_note_rounded,
                selected: false,
                onTap: () => _convertAiBlock(block),
              ),
              AppleNotesFilterPill(
                label: L10n.of(context).notesDelete,
                icon: Icons.delete_outline_rounded,
                selected: false,
                onTap: () => _deleteAiBlock(block),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _setStatus(ReadingNoteStatus next) async {
    if (_status == next) return;
    setState(() {
      _status = next;
      _dirty = true;
    });
    await _flush(recordRevision: true);
  }

  Future<void> _toggleFavorite() async {
    setState(() {
      _favorite = !_favorite;
      _dirty = true;
    });
    await _flush();
  }

  Future<void> _removeTag(String tag) async {
    setState(() {
      _tags = _tags.where((value) => value != tag).toList();
      _dirty = true;
    });
    await _flush();
  }

  Future<void> _openAddTagSheet() async {
    final isEInk = isSettingsEInkMode(context);
    final existingTags =
        ref.read(readingNoteWorkspaceProvider).valueOrNull?.tags ??
            const <ReadingNoteTag>[];
    final input = TextEditingController();
    final selectedSet = _tags.map((e) => e.trim()).toSet();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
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
          final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;

          void addTypedTag() {
            final value = input.text.trim();
            if (value.isEmpty) return;
            setSheetState(() {
              selectedSet.add(value);
              input.clear();
            });
          }

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottomInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        L10n.of(context).notesManageTags,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: isEInk
                              ? Colors.black
                              : Theme.of(ctx).colorScheme.onSurface,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () {
                          addTypedTag();
                          Navigator.pop(ctx);
                        },
                        child: Text(L10n.of(context).notesDone),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: input,
                          autofocus: existingTags.isEmpty,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => addTypedTag(),
                          decoration: InputDecoration(
                            hintText: L10n.of(context).notesNewTagHint,
                            filled: true,
                            fillColor: isEInk
                                ? Colors.white
                                : appleGroupedCardColor(ctx),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.circular(isEInk ? 0 : 10),
                              borderSide: BorderSide(
                                color: isEInk
                                    ? Colors.black
                                    : appleGroupedDividerColor(ctx),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 46,
                        child: FilledButton(
                          style: isEInk
                              ? FilledButton.styleFrom(
                                  backgroundColor: Colors.black,
                                  foregroundColor: Colors.white,
                                  shape: const RoundedRectangleBorder(),
                                )
                              : null,
                          onPressed: addTypedTag,
                          child: Text(L10n.of(context).notesAdd),
                        ),
                      ),
                    ],
                  ),
                  if (existingTags.isNotEmpty || selectedSet.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      L10n.of(context).notesTagSelectionHint,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: appleSecondaryLabelColor(ctx),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final name in <String>{
                          ...selectedSet,
                          ...existingTags.map((t) => t.name),
                        })
                          AppleNotesFilterPill(
                            label: '#$name',
                            selected: selectedSet.contains(name),
                            onTap: () => setSheetState(() {
                              if (!selectedSet.remove(name)) {
                                selectedSet.add(name);
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
    input.dispose();
    final nextTags = selectedSet.toList();
    if (mounted) {
      setState(() {
        _tags = nextTags;
        _dirty = true;
      });
      await _flush();
    }
  }

  Future<void> _shareExcerpt() async {
    final quote = (_document?.quote ?? widget.item.quote).trim();
    final excerpt = quote.isNotEmpty ? quote : _body.text.trim();
    if (excerpt.isEmpty) {
      AnxToast.show(L10n.of(context).notesNoShareQuote);
      return;
    }
    await ExcerptShareService.showShareExcerpt(
      context: context,
      bookTitle: widget.item.book.title,
      author: widget.item.book.author,
      excerpt: excerpt,
      chapter: widget.item.chapter.isEmpty ? null : widget.item.chapter,
    );
  }

  Future<void> _exportNote() async {
    await _flush();
    if (!mounted) return;
    await showNotesExportSheet(
      context: context,
      book: widget.item.book,
      items: [_currentListItem],
      title: L10n.of(context).notesExportSingle,
    );
  }

  Future<void> _trashNote() async {
    await _flush();
    await ref.read(readingNoteWorkspaceProvider.notifier).trashItem(
          _currentListItem,
        );
    if (!mounted) return;
    AnxToast.show(L10n.of(context).notesTrashed);
    widget.onDeleted?.call();
  }

  Future<void> _restoreNote() async {
    if (_document == null) return;
    await ref
        .read(readingNoteWorkspaceProvider.notifier)
        .restore(_document!.note);
    if (!mounted) return;
    setState(() => _status = ReadingNoteStatus.active);
    AnxToast.show(L10n.of(context).notesRestored);
  }

  Future<void> _confirmDeletePermanently() async {
    final note = _document?.note;
    if (note == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L10n.of(context).notesDeleteConfirmTitle),
        content: Text(L10n.of(context).notesDeleteConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(L10n.of(context).notesCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(L10n.of(context).notesDeletePermanently),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref
        .read(readingNoteWorkspaceProvider.notifier)
        .deletePermanently(note.id);
    if (!mounted) return;
    AnxToast.show(L10n.of(context).notesDeleted);
    widget.onDeleted?.call();
  }

  void _copyAiBlock(ReadingNoteBlock block) {
    final current = _body.text.trim();
    _body.text = [current, block.content.trim()]
        .where((value) => value.isNotEmpty)
        .join('\n\n');
    _body.selection = TextSelection.collapsed(offset: _body.text.length);
    _changed();
  }

  Future<void> _convertAiBlock(ReadingNoteBlock block) async {
    await _ensureDocument();
    final repository = ref.read(readingNoteRepositoryProvider);
    _document = await repository.convertAiBlockToBody(_document!, block);
    _body.text = _document!.body;
    await ref.read(readingNoteWorkspaceProvider.notifier).refresh();
    if (mounted) setState(() {});
  }

  Future<void> _deleteAiBlock(ReadingNoteBlock block) async {
    await _ensureDocument();
    _document = await ref
        .read(readingNoteRepositoryProvider)
        .deleteAiBlock(_document!, block);
    await ref.read(readingNoteWorkspaceProvider.notifier).refresh();
    if (mounted) setState(() {});
  }

  Future<void> _goToSource(ReadingNoteSource? source) async {
    final cfi = source?.cfi ?? widget.item.cfi;
    if (widget.item.book.isDeleted ||
        source?.isAvailable == false ||
        cfi == null ||
        cfi.isEmpty) {
      AnxToast.show(L10n.of(context).notesSourceUnavailableSnapshot);
      return;
    }
    await _flush();
    if (!mounted) return;
    await pushToReadingPage(ref, context, widget.item.book, cfi: cfi);
  }

  Future<void> _openKnowledgeCardFlow() async {
    await _flush();
    if (!mounted) return;
    final memory =
        await ref.read(readingMemoryProvider(widget.item.book.id).future);
    final topics = memory.topics
        .where((topic) => topic.status == ReadingMemoryItemStatus.kept)
        .toList();
    if (!mounted) return;
    if (topics.isEmpty) {
      await ref
          .read(readingMemoryProvider(widget.item.book.id).notifier)
          .collect();
      if (!mounted) return;
      AnxToast.show(L10n.of(context).notesChooseTopicFirst);
    } else {
      final selected = await showDialog<ReadingMemoryTopic>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(L10n.of(context).notesChooseTopic),
          content: SizedBox(
            width: 420,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final topic in topics)
                  ListTile(
                    minTileHeight: 56,
                    title: Text(topic.title),
                    subtitle: Text(
                      topic.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => Navigator.pop(dialogContext, topic),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(L10n.of(context).notesCancel),
            ),
          ],
        ),
      );
      if (selected == null || !mounted) return;
      AnxToast.show(
          L10n.of(context).notesTopicSelected((selected.title).toString()));
    }
    if (!mounted) return;
    await pushToReadingPage(
      ref,
      context,
      widget.item.book,
      cfi: widget.item.cfi,
      initialShowCoach: true,
    );
  }

  String _sourceLabel(ReadingNoteSourceType type) => switch (type) {
        ReadingNoteSourceType.annotation =>
          L10n.of(context).notesSourceHighlight,
        ReadingNoteSourceType.difficulty => L10n.of(context).notesDifficulty,
        ReadingNoteSourceType.aiSession => L10n.of(context).notesAiSession,
        ReadingNoteSourceType.memoryTopic =>
          L10n.of(context).notesKnowledgeTopic,
        ReadingNoteSourceType.knowledgeCard =>
          L10n.of(context).notesKnowledgeCard,
        ReadingNoteSourceType.guide => L10n.of(context).notesSourceGuide,
        ReadingNoteSourceType.quiz => L10n.of(context).notesChapterQuiz,
      };
}

class _InlineCardAction extends StatelessWidget {
  const _InlineCardAction({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final secondary = appleSecondaryLabelColor(context);
    final color = enabled
        ? (isEInk ? Colors.black : Theme.of(context).colorScheme.primary)
        : secondary.withValues(alpha: 0.6);

    return InkWell(
      onTap: onTap,
      splashFactory: isEInk ? NoSplash.splashFactory : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RemovableTagChip extends StatelessWidget {
  const _RemovableTagChip({
    required this.label,
    required this.onRemove,
  });

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      height: isEInk ? 40 : 34,
      padding: const EdgeInsets.only(left: 11, right: 6),
      decoration: BoxDecoration(
        color: isEInk
            ? Colors.black
            : theme.colorScheme.primary.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(isEInk ? 0 : 18),
        border: isEInk ? Border.all(color: Colors.black, width: 1.2) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '#$label',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isEInk ? Colors.white : theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onRemove,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(
                Icons.close_rounded,
                size: 15,
                color: isEInk ? Colors.white : theme.colorScheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomBarButton extends StatelessWidget {
  const _BottomBarButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.activeColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final color = active
        ? (activeColor ?? theme.colorScheme.primary)
        : (isEInk ? Colors.black : theme.colorScheme.onSurface);

    return InkWell(
      borderRadius: BorderRadius.circular(isEInk ? 0 : 10),
      splashFactory: isEInk ? NoSplash.splashFactory : null,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 21, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
