import 'package:anx_reader/config/feature_flags.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/reading_memory.dart';
import 'package:anx_reader/models/reading_note.dart';
import 'package:anx_reader/models/reading_note_ai.dart';
import 'package:anx_reader/page/reading_note_ai_review_page.dart';
import 'package:anx_reader/providers/reading_coach.dart';
import 'package:anx_reader/providers/reading_memory.dart';
import 'package:anx_reader/providers/reading_note_ai_organizer.dart';
import 'package:anx_reader/providers/reading_note_workspace.dart';
import 'package:anx_reader/service/book.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/book_share/excerpt_share_service.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:anx_reader/widgets/reading_note/reading_note_card.dart';
import 'package:anx_reader/widgets/reading_note/reading_note_detail.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Single-book Apple-style Reading Notes workspace.
///
/// Focuses on primary reading notes flows (`时间流` / `按章节` + one-tap Export /
/// Share / Jump-to-Source), while keeping `AI 整理`, `主题`, and `成果`
/// neatly tucked as secondary entries.
class BookReadingNotesPage extends ConsumerStatefulWidget {
  const BookReadingNotesPage({
    super.key,
    required this.book,
    this.embedded = false,
  });

  final Book book;
  final bool embedded;

  @override
  ConsumerState<BookReadingNotesPage> createState() =>
      _BookReadingNotesPageState();
}

class _BookReadingNotesPageState extends ConsumerState<BookReadingNotesPage> {
  final _searchController = TextEditingController();
  String _search = '';
  ReadingNoteBookView _view = ReadingNoteBookView.timeline;
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};
  final Set<String> _collapsedChapters = {};

  @override
  void didUpdateWidget(covariant BookReadingNotesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.book.id != widget.book.id) {
      _searchController.clear();
      _search = '';
      _selectionMode = false;
      _selectedIds.clear();
      _collapsedChapters.clear();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<ReadingNoteListItem> _filter(List<ReadingNoteListItem> all) {
    final query = _search.trim().toLowerCase();
    if (query.isEmpty) return all;
    return all.where((item) {
      return [
        item.title,
        item.body,
        item.quote,
        item.chapter,
        ...?item.document?.tags.map((t) => t.name),
      ].any((v) => v.toLowerCase().contains(query));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final notesAsync = ref.watch(bookReadingNotesProvider(widget.book.id));
    final organizerState =
        ref.watch(readingNoteAiOrganizerProvider(widget.book.id)).valueOrNull;
    final hasActiveBatch = organizerState?.activeBatch != null;

    final allItems = notesAsync.valueOrNull ?? const <ReadingNoteListItem>[];
    final items = _filter(allItems);

    final content = ColoredBox(
      color: appleGroupedBackgroundColor(context),
      child: Column(
        children: [
          if (widget.embedded)
            _buildEmbeddedHeader(context, allItems, hasActiveBatch),
          Expanded(
            child: notesAsync.when(
              loading: () => AppleNotesLoadingView(
                  label: L10n.of(context).notesLoadingBook),
              error: (error, _) => AppleNotesEmptyState(
                icon: Icons.error_outline_rounded,
                title: L10n.of(context).notesLoadBookFailed,
                subtitle: error.toString(),
              ),
              data: (_) => _buildWorkspaceBody(
                context,
                allItems: allItems,
                filteredItems: items,
                hasActiveBatch: hasActiveBatch,
              ),
            ),
          ),
          if (_selectionMode) _buildBatchActionBar(context, items),
        ],
      ),
    );

    if (widget.embedded) return content;

    return Scaffold(
      backgroundColor: appleGroupedBackgroundColor(context),
      appBar: AppBar(
        backgroundColor: appleGroupedBackgroundColor(context),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          _selectionMode
              ? L10n.of(context)
                  .notesSelectedCount((_selectedIds.length).toString())
              : widget.book.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color:
                isEInk ? Colors.black : Theme.of(context).colorScheme.onSurface,
          ),
        ),
        actions: _selectionMode
            ? [
                TextButton(
                  onPressed: () {
                    setState(() {
                      if (_selectedIds.length == items.length) {
                        _selectedIds.clear();
                      } else {
                        _selectedIds
                          ..clear()
                          ..addAll(items.map((e) => e.identity));
                      }
                    });
                  },
                  child: Text(
                    _selectedIds.length == items.length && items.isNotEmpty
                        ? L10n.of(context).notesDeselectAll
                        : L10n.of(context).notesSelectAll,
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _selectionMode = false;
                    _selectedIds.clear();
                  }),
                  child: Text(L10n.of(context).notesDone),
                ),
              ]
            : [
                if (allItems.isNotEmpty)
                  IconButton(
                    tooltip: L10n.of(context).notesExportBook,
                    icon: const Icon(Icons.ios_share_rounded, size: 21),
                    onPressed: () => showNotesExportSheet(
                      context: context,
                      book: widget.book,
                      items: allItems,
                      title: L10n.of(context).notesExportWholeBook,
                    ),
                  ),
                _buildMoreMenu(context, allItems, hasActiveBatch),
              ],
      ),
      body: SafeArea(top: false, child: content),
    );
  }

  Widget _buildEmbeddedHeader(
    BuildContext context,
    List<ReadingNoteListItem> allItems,
    bool hasActiveBatch,
  ) {
    final isEInk = isSettingsEInkMode(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.book.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: isEInk
                    ? Colors.black
                    : Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          if (allItems.isNotEmpty)
            IconButton(
              tooltip: L10n.of(context).notesExportBook,
              icon: const Icon(Icons.ios_share_rounded, size: 20),
              onPressed: () => showNotesExportSheet(
                context: context,
                book: widget.book,
                items: allItems,
                title: L10n.of(context).notesExportWholeBook,
              ),
            ),
          _buildMoreMenu(context, allItems, hasActiveBatch),
        ],
      ),
    );
  }

  Widget _buildMoreMenu(
    BuildContext context,
    List<ReadingNoteListItem> allItems,
    bool hasActiveBatch,
  ) {
    return PopupMenuButton<String>(
      tooltip: L10n.of(context).notesMoreActions,
      icon: const Icon(Icons.more_horiz_rounded),
      onSelected: (value) async {
        switch (value) {
          case 'ai':
            await _openAiOrganizer(allItems);
            break;
          case 'select':
            setState(() {
              _selectionMode = true;
              _selectedIds.clear();
            });
            break;
          case 'openBook':
            if (!widget.book.isDeleted) {
              await pushToReadingPage(ref, context, widget.book);
            } else {
              AnxToast.show(L10n.of(context).notesBookDeleted);
            }
            break;
        }
      },
      itemBuilder: (ctx) => [
        PopupMenuItem(
          value: 'ai',
          child: Row(
            children: [
              const Icon(Icons.auto_awesome_outlined, size: 19),
              const SizedBox(width: 10),
              Text(hasActiveBatch
                  ? L10n.of(context).notesContinueAiReview
                  : L10n.of(context).notesOrganizeBookAi),
            ],
          ),
        ),
        if (allItems.isNotEmpty)
          PopupMenuItem(
            value: 'select',
            child: Row(
              children: [
                Icon(Icons.checklist_rounded, size: 19),
                SizedBox(width: 10),
                Text(L10n.of(context).notesBatchManage),
              ],
            ),
          ),
        if (!widget.book.isDeleted)
          PopupMenuItem(
            value: 'openBook',
            child: Row(
              children: [
                Icon(Icons.menu_book_outlined, size: 19),
                SizedBox(width: 10),
                Text(L10n.of(context).notesContinueBook),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildWorkspaceBody(
    BuildContext context, {
    required List<ReadingNoteListItem> allItems,
    required List<ReadingNoteListItem> filteredItems,
    required bool hasActiveBatch,
  }) {
    final isEInk = isSettingsEInkMode(context);
    final secondary = appleSecondaryLabelColor(context);
    final thoughtCount =
        allItems.where((item) => item.body.trim().isNotEmpty).length;
    final favoriteCount =
        allItems.where((item) => item.document?.note.isFavorite == true).length;

    final segments = <(ReadingNoteBookView, String)>[
      (ReadingNoteBookView.timeline, L10n.of(context).notesTimeline),
      (ReadingNoteBookView.chapters, L10n.of(context).notesByChapter),
      if (FeatureFlags.readingCoach)
        (ReadingNoteBookView.topics, L10n.of(context).notesTopics),
      if (FeatureFlags.readingCoach)
        (ReadingNoteBookView.outcomes, L10n.of(context).notesOutcomes),
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Column(
            children: [
              // Compact book info header card
              AppleNoteSurfaceCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Container(
                      decoration: isEInk
                          ? BoxDecoration(
                              border: Border.all(color: Colors.black, width: 1),
                            )
                          : null,
                      child: BookCover(
                        book: widget.book,
                        width: 44,
                        height: 62,
                        radius: isEInk ? 0 : 5,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.book.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                              color: isEInk
                                  ? Colors.black
                                  : Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          if (widget.book.author.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.book.author.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  TextStyle(fontSize: 12.5, color: secondary),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            L10n.of(context).notesCountsWithFavorites(
                                (allItems.length).toString(),
                                (thoughtCount).toString(),
                                (favoriteCount > 0
                                        ? L10n.of(context).notesFavoriteSuffix(
                                            favoriteCount.toString())
                                        : '')
                                    .toString()),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (hasActiveBatch)
                      AppleNotesFilterPill(
                        label: L10n.of(context).notesAiPending,
                        icon: Icons.auto_awesome_outlined,
                        selected: true,
                        onTap: () => _openAiOrganizer(allItems),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (_view == ReadingNoteBookView.timeline ||
                  _view == ReadingNoteBookView.chapters) ...[
                AppleSettingsSearchBar(
                  controller: _searchController,
                  placeholder: L10n.of(context).notesSearchBook,
                  onChanged: (value) => setState(() => _search = value),
                  onClear: () => setState(() => _search = ''),
                ),
                const SizedBox(height: 10),
              ],
              AppleNotesSegmentedControl<ReadingNoteBookView>(
                segments: segments,
                selected: _view,
                onChanged: (next) => setState(() => _view = next),
              ),
            ],
          ),
        ),
        Expanded(
          child: switch (_view) {
            ReadingNoteBookView.topics =>
              _BookNoteTopicsView(bookId: widget.book.id),
            ReadingNoteBookView.outcomes =>
              _BookNoteOutcomesView(bookId: widget.book.id),
            ReadingNoteBookView.chapters =>
              _buildChapterList(context, filteredItems),
            ReadingNoteBookView.timeline =>
              _buildTimelineList(context, filteredItems),
          },
        ),
      ],
    );
  }

  Widget _buildTimelineList(
    BuildContext context,
    List<ReadingNoteListItem> items,
  ) {
    if (items.isEmpty) {
      return AppleNotesEmptyState(
        icon: Icons.format_quote_rounded,
        title: _search.isNotEmpty
            ? L10n.of(context).notesNoMatches
            : L10n.of(context).notesBookEmpty,
        subtitle: _search.isNotEmpty
            ? L10n.of(context).notesTryKeywords
            : L10n.of(context).notesBookEmptyHint,
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 96),
      itemCount: items.length,
      itemBuilder: (context, index) => _noteCard(items[index]),
    );
  }

  Widget _buildChapterList(
    BuildContext context,
    List<ReadingNoteListItem> items,
  ) {
    if (items.isEmpty) {
      return AppleNotesEmptyState(
        icon: Icons.view_agenda_outlined,
        title: _search.isNotEmpty
            ? L10n.of(context).notesNoChapterMatches
            : L10n.of(context).notesNoChapterGroups,
      );
    }
    final isEInk = isSettingsEInkMode(context);
    final secondary = appleSecondaryLabelColor(context);
    final grouped = <String, List<ReadingNoteListItem>>{};
    for (final item in items) {
      final key = item.chapter.trim().isEmpty
          ? L10n.of(context).notesUnchaptered
          : item.chapter.trim();
      grouped.putIfAbsent(key, () => []).add(item);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 96),
      children: [
        for (final entry in grouped.entries) ...[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() {
              if (!_collapsedChapters.remove(entry.key)) {
                _collapsedChapters.add(entry.key);
              }
            }),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
              child: Row(
                children: [
                  Icon(
                    _collapsedChapters.contains(entry.key)
                        ? Icons.chevron_right_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: isEInk ? Colors.black : secondary,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      entry.key,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: isEInk ? Colors.black : secondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    L10n.of(context)
                        .notesItemCount((entry.value.length).toString()),
                    style: TextStyle(fontSize: 12, color: secondary),
                  ),
                ],
              ),
            ),
          ),
          if (!_collapsedChapters.contains(entry.key))
            for (final item in entry.value) _noteCard(item),
        ],
      ],
    );
  }

  Widget _noteCard(ReadingNoteListItem item) {
    final checked = _selectedIds.contains(item.identity);
    return ReadingNoteCard(
      item: item,
      showBookTitle: false,
      selectionMode: _selectionMode,
      checked: checked,
      onTap: () => _selectionMode ? _toggleSelect(item) : _openDetail(item),
      onLongPress: () {
        if (!_selectionMode) {
          setState(() {
            _selectionMode = true;
            _selectedIds.add(item.identity);
          });
        }
      },
      onToggleFavorite: () =>
          ref.read(readingNoteWorkspaceProvider.notifier).toggleFavorite(item),
      onJumpToSource: () => _jumpToSource(item),
      onShareExcerpt: () => _shareExcerpt(item),
      onExport: () => showNotesExportSheet(
        context: context,
        book: item.book,
        items: [item],
        title: L10n.of(context).notesExportSingle,
      ),
      onTrash: () async {
        await ref.read(readingNoteWorkspaceProvider.notifier).trashItem(item);
        if (mounted) AnxToast.show(L10n.of(context).notesTrashed);
      },
    );
  }

  Widget _buildBatchActionBar(
    BuildContext context,
    List<ReadingNoteListItem> items,
  ) {
    final isEInk = isSettingsEInkMode(context);
    final selectedItems =
        items.where((item) => _selectedIds.contains(item.identity)).toList();

    return Container(
      decoration: BoxDecoration(
        color: isEInk ? Colors.white : appleGroupedCardColor(context),
        border: Border(
          top: BorderSide(
            color: isEInk ? Colors.black : appleGroupedDividerColor(context),
            width: isEInk ? 1.5 : 0.6,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: isEInk ? 46 : 42,
                  child: OutlinedButton.icon(
                    onPressed: selectedItems.isEmpty
                        ? null
                        : () => showNotesExportSheet(
                              context: context,
                              book: widget.book,
                              items: selectedItems,
                              title: L10n.of(context).notesExportSelected(
                                  (selectedItems.length).toString()),
                            ),
                    icon: const Icon(Icons.ios_share_rounded, size: 17),
                    label: Text(L10n.of(context).notesExport),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: isEInk ? 46 : 42,
                  child: OutlinedButton.icon(
                    onPressed: selectedItems.isEmpty
                        ? null
                        : () => _startAiOrganize(
                              ReadingNoteAiScope.selected,
                              selectedItems,
                            ),
                    icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                    label: Text(L10n.of(context).notesAiOrganize),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: isEInk ? 46 : 42,
                  child: FilledButton.icon(
                    style: isEInk
                        ? FilledButton.styleFrom(
                            backgroundColor: Colors.black,
                            foregroundColor: Colors.white,
                            shape: const RoundedRectangleBorder(),
                          )
                        : FilledButton.styleFrom(
                            backgroundColor:
                                Theme.of(context).colorScheme.error,
                            foregroundColor:
                                Theme.of(context).colorScheme.onError,
                          ),
                    onPressed: selectedItems.isEmpty
                        ? null
                        : () async {
                            final message = L10n.of(context).notesTrashedCount(
                                selectedItems.length.toString());
                            await ref
                                .read(readingNoteWorkspaceProvider.notifier)
                                .batchTrash(selectedItems);
                            if (mounted) {
                              setState(() {
                                _selectionMode = false;
                                _selectedIds.clear();
                              });
                              AnxToast.show(message);
                            }
                          },
                    icon: const Icon(Icons.delete_outline_rounded, size: 17),
                    label: Text(L10n.of(context).notesTrash),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _toggleSelect(ReadingNoteListItem item) {
    setState(() {
      if (!_selectedIds.remove(item.identity)) {
        _selectedIds.add(item.identity);
      }
    });
  }

  Future<void> _openDetail(ReadingNoteListItem item) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (routeContext) => Scaffold(
          backgroundColor: appleGroupedBackgroundColor(routeContext),
          appBar: AppBar(
            backgroundColor: appleGroupedBackgroundColor(routeContext),
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            title: Text(
              item.title.trim().isEmpty
                  ? L10n.of(context).notesDetail
                  : item.title.trim(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
          ),
          body: SafeArea(
            top: false,
            child: ReadingNoteDetail(
              item: item,
              onDeleted: () {
                if (Navigator.of(routeContext).canPop()) {
                  Navigator.of(routeContext).pop();
                }
              },
            ),
          ),
        ),
      ),
    );
    if (mounted) {
      await ref.read(readingNoteWorkspaceProvider.notifier).refresh();
    }
  }

  Future<void> _jumpToSource(ReadingNoteListItem item) async {
    final cfi = item.cfi;
    if (item.book.isDeleted || cfi == null || cfi.isEmpty) {
      AnxToast.show(L10n.of(context).notesSourceUnavailableSnapshot);
      return;
    }
    await pushToReadingPage(ref, context, item.book, cfi: cfi);
  }

  Future<void> _shareExcerpt(ReadingNoteListItem item) async {
    final excerpt =
        item.quote.trim().isNotEmpty ? item.quote.trim() : item.body.trim();
    if (excerpt.isEmpty) {
      AnxToast.show(L10n.of(context).notesNoShareQuote);
      return;
    }
    await ExcerptShareService.showShareExcerpt(
      context: context,
      bookTitle: item.book.title,
      author: item.book.author,
      excerpt: excerpt,
      chapter: item.chapter.isEmpty ? null : item.chapter,
    );
  }

  Future<void> _openAiOrganizer(List<ReadingNoteListItem> allItems) async {
    final organizer =
        await ref.read(readingNoteAiOrganizerProvider(widget.book.id).future);
    if (!mounted) return;
    if (organizer.activeBatch != null) {
      await _pushAiReview();
      return;
    }
    if (allItems.isEmpty) {
      AnxToast.show(L10n.of(context).notesNothingToOrganize);
      return;
    }
    final isEInk = isSettingsEInkMode(context);
    final selectedItems =
        allItems.where((item) => _selectedIds.contains(item.identity)).toList();
    final scope = await showModalBottomSheet<ReadingNoteAiScope>(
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
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                L10n.of(sheetContext).readingNoteAiOrganize,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: isEInk
                      ? Colors.black
                      : Theme.of(sheetContext).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              AppleNoteSurfaceCard(
                padding: EdgeInsets.zero,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selectedItems.isNotEmpty)
                      ListTile(
                        minTileHeight: 54,
                        leading: const Icon(Icons.checklist_rounded),
                        title: Text(L10n.of(context).notesOrganizeSelected(
                            (selectedItems.length).toString())),
                        onTap: () => Navigator.pop(
                            sheetContext, ReadingNoteAiScope.selected),
                      ),
                    ListTile(
                      minTileHeight: 54,
                      leading: const Icon(Icons.inbox_outlined),
                      title: Text(L10n.of(context).notesOrganizeInbox),
                      onTap: () =>
                          Navigator.pop(sheetContext, ReadingNoteAiScope.inbox),
                    ),
                    Divider(
                      height: 0.5,
                      thickness: isEInk ? 1 : 0.5,
                      indent: 48,
                      color: appleGroupedDividerColor(sheetContext),
                    ),
                    ListTile(
                      minTileHeight: 54,
                      leading: const Icon(Icons.menu_book_outlined),
                      title: Text(L10n.of(context).notesOrganizeCurrentList),
                      subtitle: Text(L10n.of(context)
                          .notesTotalCount((allItems.length).toString())),
                      onTap: () => Navigator.pop(
                          sheetContext, ReadingNoteAiScope.filtered),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (scope == null || !mounted) return;
    await _startAiOrganize(scope, allItems);
  }

  Future<void> _startAiOrganize(
    ReadingNoteAiScope scope,
    List<ReadingNoteListItem> visibleItems,
  ) async {
    try {
      await ref
          .read(readingNoteAiOrganizerProvider(widget.book.id).notifier)
          .start(
            book: widget.book,
            scope: scope,
            visibleItems: visibleItems,
            selectedIdentities: _selectedIds,
          );
    } catch (error) {
      if (mounted)
        AnxToast.show(L10n.of(context).notesAiStartFailed((error).toString()));
      return;
    }
    if (!mounted) return;
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
    await _pushAiReview();
  }

  Future<void> _pushAiReview() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ReadingNoteAiReviewPage(book: widget.book),
      ),
    );
    if (mounted) {
      await ref.read(readingNoteWorkspaceProvider.notifier).refresh();
    }
  }
}

class _BookNoteTopicsView extends ConsumerWidget {
  const _BookNoteTopicsView({required this.bookId});
  final int bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final secondary = appleSecondaryLabelColor(context);
    return ref.watch(readingMemoryProvider(bookId)).when(
          loading: () =>
              AppleNotesLoadingView(label: L10n.of(context).notesLoadingTopics),
          error: (error, _) => AppleNotesEmptyState(
            icon: Icons.error_outline_rounded,
            title: L10n.of(context).notesTopicsLoadFailed,
            subtitle: error.toString(),
          ),
          data: (state) {
            final topics = state.topics
                .where((topic) => topic.status == ReadingMemoryItemStatus.kept)
                .toList();
            if (topics.isEmpty) {
              return AppleNotesEmptyState(
                icon: Icons.topic_outlined,
                title: L10n.of(context).notesNoSavedTopics,
                subtitle: L10n.of(context).notesNoSavedTopicsHint,
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              children: [
                for (final topic in topics)
                  AppleNoteSurfaceCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.topic_outlined, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                topic.title,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              L10n.of(context).notesSourceCount(
                                  (topic.sourceIds.length).toString()),
                              style: TextStyle(fontSize: 12, color: secondary),
                            ),
                          ],
                        ),
                        if (topic.summary.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            topic.summary.trim(),
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              color: secondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          },
        );
  }
}

class _BookNoteOutcomesView extends ConsumerWidget {
  const _BookNoteOutcomesView({required this.bookId});
  final int bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final coach = ref.watch(readingCoachProvider(bookId));
    final memory = ref.watch(readingMemoryProvider(bookId));
    if (coach.isLoading || memory.isLoading) {
      return AppleNotesLoadingView(
          label: L10n.of(context).notesLoadingOutcomes);
    }
    if (coach.hasError || memory.hasError) {
      return AppleNotesEmptyState(
        icon: Icons.error_outline_rounded,
        title: L10n.of(context).notesOutcomesLoadFailed,
      );
    }
    final isEInk = isSettingsEInkMode(context);
    final secondary = appleSecondaryLabelColor(context);
    final coachState = coach.requireValue;
    final memoryState = memory.requireValue;
    final rows = <(IconData, String, String)>[
      (
        Icons.explore_outlined,
        L10n.of(context).notesInspectionGuide,
        coachState.guide.status.name
      ),
      (
        Icons.question_answer_outlined,
        L10n.of(context).notesFourQuestions,
        L10n.of(context)
            .notesAnsweredCount((coachState.guide.answers.length).toString()),
      ),
      (
        Icons.quiz_outlined,
        L10n.of(context).notesChapterQuiz,
        L10n.of(context)
            .notesChapterCount((coachState.quizzes.length).toString())
      ),
      (
        Icons.inventory_2_outlined,
        L10n.of(context).notesDifficultyInbox,
        L10n.of(context)
            .notesItemCount((coachState.difficulties.length).toString()),
      ),
      (
        Icons.style_outlined,
        L10n.of(context).notesKnowledgeCard,
        L10n.of(context).notesCardCount((memoryState.cards.length).toString())
      ),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        AppleNoteSurfaceCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 0.5,
                    thickness: isEInk ? 1 : 0.5,
                    indent: 48,
                    color: appleGroupedDividerColor(context),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Icon(rows[i].$1, size: 20),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          rows[i].$2,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Text(
                        rows[i].$3,
                        style: TextStyle(fontSize: 13.5, color: secondary),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
