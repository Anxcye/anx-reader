import 'package:anx_reader/l10n/generated/L10n.dart';
import 'dart:async';

import 'package:anx_reader/config/feature_flags.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/reading_note.dart';
import 'package:anx_reader/page/book_reading_notes_page.dart';
import 'package:anx_reader/providers/reading_note_workspace.dart';
import 'package:anx_reader/service/book.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/book_share/excerpt_share_service.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:anx_reader/widgets/reading_note/note_book_summary_card.dart';
import 'package:anx_reader/widgets/reading_note/reading_note_card.dart';
import 'package:anx_reader/widgets/reading_note/reading_note_detail.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'package:anx_reader/widgets/reading_note/reading_note_detail.dart'
    show ReadingNoteDetail;

/// Apple-style dual-view Notes home page (`按书整理` ↔ `全部笔记`) with full
/// Light, Dark, and E-INK monochrome print support.
class NotesPage extends ConsumerStatefulWidget {
  const NotesPage({
    super.key,
    this.controller,
    this.embeddedInHub = false,
  });

  final ScrollController? controller;
  final bool embeddedInHub;

  @override
  ConsumerState<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends ConsumerState<NotesPage> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};
  int? _tabletSelectedBookId;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      ref.read(readingNoteWorkspaceProvider.notifier).setSearch(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(readingNoteWorkspaceProvider);
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      backgroundColor: appleGroupedBackgroundColor(context),
      body: SafeArea(
        top: !widget.embeddedInHub,
        bottom: false,
        child: workspace.when(
          loading: () =>
              AppleNotesLoadingView(label: L10n.of(context).notesLoading),
          error: (error, _) => AppleNotesEmptyState(
            icon: Icons.error_outline_rounded,
            title: L10n.of(context).notesLoadFailed,
            subtitle: error.toString(),
            action: FilledButton(
              onPressed: () =>
                  ref.read(readingNoteWorkspaceProvider.notifier).refresh(),
              child: Text(L10n.of(context).notesRetry),
            ),
          ),
          data: (state) => isWide
              ? _buildWideLayout(context, state)
              : _buildMobileLayout(context, state),
        ),
      ),
    );
  }

  Widget _buildMobileLayout(
    BuildContext context,
    ReadingNoteWorkspaceState state,
  ) {
    return Column(
      children: [
        _buildTopHeader(context, state),
        if (state.homeMode == ReadingNoteHomeMode.allNotes)
          _buildCollectionStrip(context, state),
        Expanded(
          child: state.homeMode == ReadingNoteHomeMode.byBook
              ? _buildBookSummariesList(context, state, isWide: false)
              : _buildAllNotesList(context, state, isWide: false),
        ),
        if (_selectionMode && state.homeMode == ReadingNoteHomeMode.allNotes)
          _buildAllNotesBatchBar(context, state),
      ],
    );
  }

  Widget _buildWideLayout(
    BuildContext context,
    ReadingNoteWorkspaceState state,
  ) {
    final isEInk = isSettingsEInkMode(context);
    final dividerColor = appleGroupedDividerColor(context);

    Widget rightPane;
    if (state.homeMode == ReadingNoteHomeMode.byBook) {
      final selectedSummary = state.bookSummaries
              .where((s) => s.book.id == _tabletSelectedBookId)
              .firstOrNull ??
          state.bookSummaries.firstOrNull;
      rightPane = selectedSummary == null
          ? AppleNotesEmptyState(
              icon: Icons.library_books_outlined,
              title: L10n.of(context).notesChooseBook,
            )
          : BookReadingNotesPage(
              key: ValueKey('book-pane-${selectedSummary.book.id}'),
              book: selectedSummary.book,
              embedded: true,
            );
    } else {
      final selectedItem = state.selected ?? state.items.firstOrNull;
      rightPane = selectedItem == null
          ? AppleNotesEmptyState(
              icon: Icons.format_quote_rounded,
              title: L10n.of(context).notesChooseNote,
            )
          : ReadingNoteDetail(
              key: ValueKey('detail-pane-${selectedItem.identity}'),
              item: selectedItem,
            );
    }

    return Row(
      children: [
        SizedBox(
          width: 390,
          child: Column(
            children: [
              _buildTopHeader(context, state),
              if (state.homeMode == ReadingNoteHomeMode.allNotes)
                _buildCollectionStrip(context, state),
              Expanded(
                child: state.homeMode == ReadingNoteHomeMode.byBook
                    ? _buildBookSummariesList(context, state, isWide: true)
                    : _buildAllNotesList(context, state, isWide: true),
              ),
              if (_selectionMode &&
                  state.homeMode == ReadingNoteHomeMode.allNotes)
                _buildAllNotesBatchBar(context, state),
            ],
          ),
        ),
        VerticalDivider(
          width: isEInk ? 1.5 : 1,
          thickness: isEInk ? 1.5 : 0.7,
          color: dividerColor,
        ),
        Expanded(child: rightPane),
      ],
    );
  }

  Widget _buildTopHeader(
    BuildContext context,
    ReadingNoteWorkspaceState state,
  ) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final secondary = appleSecondaryLabelColor(context);

    final totalBooks = state.bookSummaries.length;
    final totalNotes = state.bookSummaries.fold<int>(
      0,
      (sum, item) => sum + item.totalCount,
    );

    void toggleMode(ReadingNoteHomeMode next) {
      if (_selectionMode) {
        setState(() {
          _selectionMode = false;
          _selectedIds.clear();
        });
      }
      ref.read(readingNoteWorkspaceProvider.notifier).setHomeMode(next);
    }

    if (widget.embeddedInHub) {
      final isAllNotes = state.homeMode == ReadingNoteHomeMode.allNotes;
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: AppleSettingsSearchBar(
                controller: _searchController,
                placeholder: L10n.of(context).notesSearchAll,
                onChanged: _onSearchChanged,
                onClear: () {
                  _searchDebounce?.cancel();
                  ref.read(readingNoteWorkspaceProvider.notifier).setSearch('');
                },
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: isEInk ? 46 : 40,
              child: OutlinedButton.icon(
                key: const ValueKey('notes-embedded-mode-toggle'),
                style: OutlinedButton.styleFrom(
                  foregroundColor:
                      isEInk ? Colors.black : theme.colorScheme.onSurface,
                  backgroundColor:
                      isEInk ? Colors.white : appleGroupedCardColor(context),
                  side: BorderSide(
                    color: isEInk
                        ? Colors.black
                        : appleGroupedDividerColor(context),
                    width: isEInk ? 1.2 : 0.8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(isEInk ? 0 : 10),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: () => toggleMode(
                  isAllNotes
                      ? ReadingNoteHomeMode.byBook
                      : ReadingNoteHomeMode.allNotes,
                ),
                icon: Icon(
                  isAllNotes
                      ? Icons.menu_book_outlined
                      : Icons.view_agenda_outlined,
                  size: 16,
                ),
                label: Text(
                  isAllNotes
                      ? L10n.of(context).notesAll
                      : L10n.of(context).notesBooksView,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            if (isAllNotes && state.items.isNotEmpty) ...[
              const SizedBox(width: 4),
              TextButton(
                onPressed: () => setState(() {
                  _selectionMode = !_selectionMode;
                  _selectedIds.clear();
                }),
                child: Text(
                  _selectionMode
                      ? L10n.of(context).notesDone
                      : L10n.of(context).notesSelect,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AnxEditorialTokens.of(context).accentPrimary,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      L10n.of(context).notesTitle,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                        color:
                            isEInk ? Colors.black : theme.colorScheme.onSurface,
                      ),
                    ),
                    if (totalNotes > 0)
                      Text(
                        L10n.of(context).notesBookNoteCounts(
                            (totalBooks).toString(), (totalNotes).toString()),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: secondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (state.homeMode == ReadingNoteHomeMode.allNotes &&
                  state.items.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() {
                    _selectionMode = !_selectionMode;
                    _selectedIds.clear();
                  }),
                  child: Text(
                    _selectionMode
                        ? L10n.of(context).notesDone
                        : L10n.of(context).notesSelect,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isEInk ? Colors.black : theme.colorScheme.primary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          AppleSettingsSearchBar(
            controller: _searchController,
            placeholder: L10n.of(context).notesSearchAll,
            onChanged: _onSearchChanged,
            onClear: () {
              _searchDebounce?.cancel();
              ref.read(readingNoteWorkspaceProvider.notifier).setSearch('');
            },
          ),
          const SizedBox(height: 10),
          AppleNotesSegmentedControl<ReadingNoteHomeMode>(
            segments: [
              (ReadingNoteHomeMode.byBook, L10n.of(context).notesByBook),
              (ReadingNoteHomeMode.allNotes, L10n.of(context).notesAllNotes),
            ],
            selected: state.homeMode,
            onChanged: (mode) {
              if (_selectionMode) {
                setState(() {
                  _selectionMode = false;
                  _selectedIds.clear();
                });
              }
              ref.read(readingNoteWorkspaceProvider.notifier).setHomeMode(mode);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCollectionStrip(
    BuildContext context,
    ReadingNoteWorkspaceState state,
  ) {
    final notifier = ref.read(readingNoteWorkspaceProvider.notifier);
    final activeTag = state.collection == ReadingNoteCollection.tag
        ? state.tags.where((t) => t.id == state.tagId).firstOrNull
        : null;

    return SizedBox(
      height: isSettingsEInkMode(context) ? 46 : 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        children: [
          AppleNotesFilterPill(
            label: L10n.of(context).notesAll,
            selected: state.collection == ReadingNoteCollection.recent ||
                state.collection == ReadingNoteCollection.allBooks,
            onTap: () => notifier.setCollection(ReadingNoteCollection.recent),
          ),
          const SizedBox(width: 8),
          AppleNotesFilterPill(
            label: L10n.of(context).notesFavorites,
            icon: Icons.star_outline_rounded,
            selected: state.collection == ReadingNoteCollection.favorites,
            onTap: () =>
                notifier.setCollection(ReadingNoteCollection.favorites),
          ),
          const SizedBox(width: 8),
          AppleNotesFilterPill(
            label: L10n.of(context).notesInbox,
            icon: Icons.inbox_outlined,
            selected: state.collection == ReadingNoteCollection.inbox,
            onTap: () => notifier.setCollection(ReadingNoteCollection.inbox),
          ),
          const SizedBox(width: 8),
          AppleNotesFilterPill(
            label: L10n.of(context).notesDifficulty,
            icon: Icons.help_outline_rounded,
            selected: state.collection == ReadingNoteCollection.questions,
            onTap: () =>
                notifier.setCollection(ReadingNoteCollection.questions),
          ),
          if (FeatureFlags.readingCoach) ...[
            const SizedBox(width: 8),
            AppleNotesFilterPill(
              label: L10n.of(context).notesActiveReading,
              icon: Icons.auto_awesome_outlined,
              selected: state.collection == ReadingNoteCollection.activeReading,
              onTap: () =>
                  notifier.setCollection(ReadingNoteCollection.activeReading),
            ),
          ],
          if (state.tags.isNotEmpty) ...[
            const SizedBox(width: 8),
            AppleNotesFilterPill(
              label: activeTag != null
                  ? '#${activeTag.name}'
                  : L10n.of(context).notesTags,
              icon: Icons.sell_outlined,
              trailingIcon: Icons.keyboard_arrow_down_rounded,
              selected: state.collection == ReadingNoteCollection.tag,
              onTap: () => _openTagFilterSheet(context, state),
            ),
          ],
          const SizedBox(width: 8),
          AppleNotesFilterPill(
            label: L10n.of(context).notesTrash,
            icon: Icons.delete_outline_rounded,
            selected: state.collection == ReadingNoteCollection.trash,
            onTap: () => notifier.setCollection(ReadingNoteCollection.trash),
          ),
        ],
      ),
    );
  }

  Widget _buildBookSummariesList(
    BuildContext context,
    ReadingNoteWorkspaceState state, {
    required bool isWide,
  }) {
    final summaries = state.bookSummaries;
    if (summaries.isEmpty) {
      return AppleNotesEmptyState(
        icon: Icons.auto_stories_outlined,
        title: state.search.isNotEmpty
            ? L10n.of(context).notesNoBookMatches
            : L10n.of(context).notesEmpty,
        subtitle: state.search.isNotEmpty
            ? L10n.of(context).notesTrySearch
            : L10n.of(context).notesEmptyHint,
      );
    }

    final activeBookId = _tabletSelectedBookId ?? summaries.first.book.id;

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(readingNoteWorkspaceProvider.notifier).refresh(),
      child: ListView.builder(
        controller: widget.controller,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        itemCount: summaries.length,
        itemBuilder: (context, index) {
          final summary = summaries[index];
          return NoteBookSummaryCard(
            summary: summary,
            selected: isWide && summary.book.id == activeBookId,
            onTap: () => _openBookWorkspace(summary.book, isWide: isWide),
          );
        },
      ),
    );
  }

  Widget _buildAllNotesList(
    BuildContext context,
    ReadingNoteWorkspaceState state, {
    required bool isWide,
  }) {
    final items = state.items;
    if (items.isEmpty) {
      final (icon, title, subtitle) = switch (state.collection) {
        ReadingNoteCollection.trash => (
            Icons.delete_outline_rounded,
            L10n.of(context).notesTrashEmpty,
            L10n.of(context).notesTrashEmptyHint,
          ),
        ReadingNoteCollection.favorites => (
            Icons.star_outline_rounded,
            L10n.of(context).notesFavoritesEmpty,
            L10n.of(context).notesFavoritesEmptyHint,
          ),
        ReadingNoteCollection.inbox => (
            Icons.inbox_outlined,
            L10n.of(context).notesInboxEmpty,
            L10n.of(context).notesInboxEmptyHint,
          ),
        _ => (
            Icons.format_quote_rounded,
            state.search.isNotEmpty
                ? L10n.of(context).notesNoMatches
                : L10n.of(context).notesEmpty,
            state.search.isNotEmpty
                ? L10n.of(context).notesTryFilters
                : L10n.of(context).notesStartHint,
          ),
      };
      return AppleNotesEmptyState(
        icon: icon,
        title: title,
        subtitle: subtitle,
      );
    }

    final isTrash = state.collection == ReadingNoteCollection.trash;

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(readingNoteWorkspaceProvider.notifier).refresh(),
      child: ListView.builder(
        controller: widget.controller,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          final checked = _selectedIds.contains(item.identity);
          return ReadingNoteCard(
            item: item,
            showBookTitle: true,
            selected: isWide && state.selectedIdentity == item.identity,
            selectionMode: _selectionMode,
            checked: checked,
            onTap: () => _selectionMode
                ? _toggleSelected(item)
                : _openNoteDetail(item, isWide: isWide),
            onLongPress: () {
              if (!_selectionMode) {
                setState(() {
                  _selectionMode = true;
                  _selectedIds.add(item.identity);
                });
              }
            },
            onToggleFavorite: isTrash
                ? null
                : () => ref
                    .read(readingNoteWorkspaceProvider.notifier)
                    .toggleFavorite(item),
            onJumpToSource: () => _jumpToSource(item),
            onShareExcerpt: () => _shareExcerpt(item),
            onExport: () => showNotesExportSheet(
              context: context,
              book: item.book,
              items: [item],
              title: L10n.of(context).notesExportSingle,
            ),
            onTrash: isTrash
                ? null
                : () async {
                    final message = L10n.of(context).notesTrashed;
                    await ref
                        .read(readingNoteWorkspaceProvider.notifier)
                        .trashItem(item);
                    if (mounted) AnxToast.show(message);
                  },
          );
        },
      ),
    );
  }

  Widget _buildAllNotesBatchBar(
    BuildContext context,
    ReadingNoteWorkspaceState state,
  ) {
    final isEInk = isSettingsEInkMode(context);
    final selectedItems = state.items
        .where((item) => _selectedIds.contains(item.identity))
        .toList();
    final singleBook = selectedItems.isNotEmpty &&
        selectedItems.every((i) => i.book.id == selectedItems.first.book.id);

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
              Text(
                L10n.of(context)
                    .notesSelectedShort((selectedItems.length).toString()),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: appleSecondaryLabelColor(context),
                ),
              ),
              const Spacer(),
              if (singleBook) ...[
                SizedBox(
                  height: isEInk ? 44 : 40,
                  child: OutlinedButton.icon(
                    onPressed: () => showNotesExportSheet(
                      context: context,
                      book: selectedItems.first.book,
                      items: selectedItems,
                      title: L10n.of(context).notesExportSelected(
                          (selectedItems.length).toString()),
                    ),
                    icon: const Icon(Icons.ios_share_rounded, size: 17),
                    label: Text(L10n.of(context).notesExport),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (state.collection != ReadingNoteCollection.trash)
                SizedBox(
                  height: isEInk ? 44 : 40,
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
                    label: Text(L10n.of(context).notesMoveToTrash),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _toggleSelected(ReadingNoteListItem item) {
    setState(() {
      if (!_selectedIds.remove(item.identity)) {
        _selectedIds.add(item.identity);
      }
    });
  }

  Future<void> _openBookWorkspace(Book book, {required bool isWide}) async {
    if (isWide) {
      setState(() => _tabletSelectedBookId = book.id);
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => BookReadingNotesPage(book: book)),
    );
    if (mounted) {
      await ref.read(readingNoteWorkspaceProvider.notifier).refresh();
    }
  }

  Future<void> _openNoteDetail(
    ReadingNoteListItem item, {
    required bool isWide,
  }) async {
    if (isWide) {
      ref.read(readingNoteWorkspaceProvider.notifier).select(item.identity);
      return;
    }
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

  Future<void> _openTagFilterSheet(
    BuildContext context,
    ReadingNoteWorkspaceState state,
  ) async {
    final isEInk = isSettingsEInkMode(context);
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
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    L10n.of(context).notesFilterTag,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: isEInk
                          ? Colors.black
                          : Theme.of(sheetContext).colorScheme.onSurface,
                    ),
                  ),
                  const Spacer(),
                  if (state.collection == ReadingNoteCollection.tag)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        ref
                            .read(readingNoteWorkspaceProvider.notifier)
                            .setCollection(ReadingNoteCollection.recent);
                      },
                      child: Text(L10n.of(context).notesClearTagFilter),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tag in state.tags)
                    AppleNotesFilterPill(
                      label: '#${tag.name}',
                      selected: state.collection == ReadingNoteCollection.tag &&
                          state.tagId == tag.id,
                      onTap: () {
                        Navigator.pop(sheetContext);
                        ref
                            .read(readingNoteWorkspaceProvider.notifier)
                            .setCollection(
                              ReadingNoteCollection.tag,
                              tagId: tag.id,
                            );
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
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
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
