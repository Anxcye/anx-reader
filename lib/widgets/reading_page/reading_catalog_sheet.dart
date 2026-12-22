import 'dart:math' as math;

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:anx_reader/page/book_player/epub_player.dart';
import 'package:anx_reader/providers/book_notes.dart';
import 'package:anx_reader/providers/toc_search.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:anx_reader/widgets/book_notes/book_note_tile.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/common/progressive_sheet.dart';
import 'package:anx_reader/widgets/reading_page/reading_workspace_host.dart';
import 'package:anx_reader/widgets/reading_page/widgets/book_toc.dart';
import 'package:anx_reader/widgets/reading_page/widgets/bookmark.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

enum ReadingCatalogTab { toc, search, notes }

enum ReadingCatalogNoteFilter { all, ideas, highlights, bookmarks }

/// Opens the WeRead-style rounded bottom catalog drawer on narrow screens
/// and a clean left-aligned side drawer on wide screens (>= 840dp).
Future<void> showReadingCatalogSheet({
  required BuildContext context,
  required Book book,
  required GlobalKey<EpubPlayerState> epubPlayerKey,
  required Function hideAppBarAndBottomBar,
  ReadingCatalogTab initialTab = ReadingCatalogTab.toc,
  String? initialSearchQuery,
  ValueChanged<String>? onNavigateCfi,
}) {
  final isWide =
      ReadingWorkspaceHost.usesSplit(MediaQuery.sizeOf(context).width);
  final isEInk = Prefs().eInkMode;

  if (isWide) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: L10n.of(context).readingBarContents,
      barrierColor:
          isEInk ? Colors.transparent : Colors.black.withValues(alpha: 0.32),
      transitionDuration:
          isEInk ? Duration.zero : const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, _, __) => Align(
        alignment: Alignment.centerLeft,
        child: PointerInterceptor(
          child: Material(
            color: isEInk
                ? Colors.white
                : AnxEditorialTokens.of(dialogContext).bgSurface,
            surfaceTintColor: isEInk ? Colors.transparent : null,
            elevation: isEInk ? 0 : 8,
            shape: isEInk
                ? const Border(
                    right: BorderSide(color: Colors.black, width: 1.5),
                  )
                : null,
            child: SizedBox(
              width:
                  math.min(MediaQuery.sizeOf(dialogContext).width * 0.45, 420),
              height: double.infinity,
              child: SafeArea(
                child: ReadingCatalogSheet(
                  book: book,
                  epubPlayerKey: epubPlayerKey,
                  hideAppBarAndBottomBar: hideAppBarAndBottomBar,
                  initialTab: initialTab,
                  initialSearchQuery: initialSearchQuery,
                  onNavigateCfi: onNavigateCfi,
                  onClose: () => Navigator.of(dialogContext).pop(),
                ),
              ),
            ),
          ),
        ),
      ),
      transitionBuilder: isEInk
          ? (_, __, ___, child) => child
          : (_, animation, __, child) => SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(-1, 0),
                  end: Offset.zero,
                ).animate(CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                )),
                child: child,
              ),
    );
  }

  final sheetController = ProgressiveSheetController(
    initialDetent: SheetDetent.half,
  );
  return showProgressiveSheet<void>(
    context: context,
    controller: sheetController,
    initialDetent: SheetDetent.half,
    halfFraction: 0.56,
    fullFraction: 0.94,
    expandOnKeyboard: true,
    showBuiltInChrome: false,
    builder: (sheetContext) => PointerInterceptor(
      child: ReadingCatalogSheet(
        book: book,
        epubPlayerKey: epubPlayerKey,
        hideAppBarAndBottomBar: hideAppBarAndBottomBar,
        initialTab: initialTab,
        initialSearchQuery: initialSearchQuery,
        onNavigateCfi: onNavigateCfi,
        sheetController: sheetController,
        onClose: () => Navigator.of(sheetContext).pop(),
      ),
    ),
  ).whenComplete(sheetController.dispose);
}

class ReadingCatalogSheet extends ConsumerStatefulWidget {
  const ReadingCatalogSheet({
    super.key,
    required this.book,
    required this.epubPlayerKey,
    required this.hideAppBarAndBottomBar,
    required this.onClose,
    this.initialTab = ReadingCatalogTab.toc,
    this.initialSearchQuery,
    this.onNavigateCfi,
    this.sheetController,
  });

  final Book book;
  final GlobalKey<EpubPlayerState> epubPlayerKey;
  final Function hideAppBarAndBottomBar;
  final VoidCallback onClose;
  final ReadingCatalogTab initialTab;
  final String? initialSearchQuery;
  final ValueChanged<String>? onNavigateCfi;
  final ProgressiveSheetController? sheetController;

  @override
  ConsumerState<ReadingCatalogSheet> createState() =>
      _ReadingCatalogSheetState();
}

class _ReadingCatalogSheetState extends ConsumerState<ReadingCatalogSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final TextEditingController _searchController;
  ReadingCatalogNoteFilter _noteFilter = ReadingCatalogNoteFilter.all;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab.index,
    );
    final initialQuery = widget.initialSearchQuery?.trim() ??
        ref.read(tocSearchProvider).query ??
        '';
    _searchController = TextEditingController(text: initialQuery);
    if (widget.initialSearchQuery != null &&
        widget.initialSearchQuery!.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.epubPlayerKey.currentState?.search(
          widget.initialSearchQuery!.trim(),
        );
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _jumpToCfi(String cfi) {
    widget.hideAppBarAndBottomBar(false);
    if (widget.onNavigateCfi != null) {
      widget.onNavigateCfi!(cfi);
    } else {
      widget.epubPlayerKey.currentState?.goToCfi(cfi);
    }
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    final theme = Theme.of(context);
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = Prefs().eInkMode || tokens.isEInk;
    final minTap = tokens.minTapTarget;
    final progress = ((widget.epubPlayerKey.currentState?.percentage ??
                widget.book.readingPercentage) *
            100)
        .clamp(0, 100)
        .toStringAsFixed(1);

    return Column(
      children: [
        // Book summary header
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                height: 46,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(isEInk ? 0 : 4),
                  child: BookCover(book: widget.book, radius: isEInk ? 0 : 4),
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
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${widget.book.author.isNotEmpty ? '${widget.book.author} · ' : ''}$progress%',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.sheetController != null &&
                  !ProgressiveSheetHost.usesSplit(
                    MediaQuery.sizeOf(context).width,
                  ))
                ListenableBuilder(
                  listenable: widget.sheetController!,
                  builder: (context, _) {
                    final isFull = widget.sheetController!.isFull;
                    return IconButton(
                      key: const ValueKey('catalog-sheet-toggle-btn'),
                      constraints: BoxConstraints(
                        minWidth: minTap,
                        minHeight: minTap,
                      ),
                      tooltip: isFull
                          ? L10n.of(context).readerCollapseSheet
                          : L10n.of(context).readerExpandSheet,
                      onPressed: () {
                        FocusManager.instance.primaryFocus?.unfocus();
                        widget.sheetController!.toggleExpanded();
                      },
                      icon: Icon(
                        isFull ? Icons.unfold_less : Icons.unfold_more,
                      ),
                    );
                  },
                ),
              IconButton(
                tooltip: l.selectionContinue,
                constraints: BoxConstraints(
                  minWidth: minTap,
                  minHeight: minTap,
                ),
                onPressed: widget.onClose,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: l.readingBarContents),
            Tab(text: l.readingCatalogSearchTab),
            Tab(text: l.readingCatalogNotesTab),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: BookToc(
                  epubPlayerKey: widget.epubPlayerKey,
                  hideAppBarAndBottomBar: widget.hideAppBarAndBottomBar,
                  closeDrawer: widget.onClose,
                  showSearchBar: false,
                ),
              ),
              _buildSearchTab(context),
              _buildNotesAndBookmarksTab(context),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSearchTab(BuildContext context) {
    final l = L10n.of(context);
    final isEInk = Prefs().eInkMode;
    final tocSearchState = ref.watch(tocSearchProvider);
    final results = tocSearchState.results;
    final isSearching = tocSearchState.isSearching;
    final progressValue = tocSearchState.progress <= 0.0
        ? null
        : tocSearchState.progress.clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        children: [
          TextField(
            key: const ValueKey('catalog-search-input'),
            controller: _searchController,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: l.readingCatalogSearchTab,
              prefixIcon: const Icon(Icons.search),
              suffixIcon:
                  _searchController.text.isNotEmpty || tocSearchState.isActive
                      ? IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            setState(() => _searchController.clear());
                            widget.epubPlayerKey.currentState?.clearSearch();
                          },
                        )
                      : null,
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(isEInk ? 0 : 24),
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
            onChanged: (_) => setState(() {}),
            onSubmitted: (value) {
              final trimmed = value.trim();
              if (trimmed.isEmpty) {
                widget.epubPlayerKey.currentState?.clearSearch();
              } else {
                widget.epubPlayerKey.currentState?.search(trimmed);
              }
            },
          ),
          if (isSearching) ...[
            const SizedBox(height: 8),
            if (isEInk)
              progressValue != null
                  ? Container(
                      height: 8,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: Colors.black, width: 1),
                      ),
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: progressValue,
                        heightFactor: 1,
                        child: const ColoredBox(color: Colors.black),
                      ),
                    )
                  : Text(
                      '${l.readingCatalogSearchTab}…',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.black,
                            fontWeight: FontWeight.w500,
                          ),
                    )
            else
              LinearProgressIndicator(value: progressValue),
          ],
          const SizedBox(height: 8),
          Expanded(
            child: results.isEmpty
                ? Center(
                    child: Text(
                      tocSearchState.isActive
                          ? (isSearching
                              ? l.selectionSaving
                              : l.selectionLookupEmpty)
                          : l.readingCatalogSearchTab,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  )
                : ListView.builder(
                    itemCount: results.length,
                    itemBuilder: (context, index) => searchResultWidget(
                      searchResult: results[index],
                      hideAppBarAndBottomBar: widget.hideAppBarAndBottomBar,
                      epubPlayerKey: widget.epubPlayerKey,
                      closeDrawer: widget.onClose,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotesAndBookmarksTab(BuildContext context) {
    final l = L10n.of(context);
    final isEInk = Prefs().eInkMode;
    final notesAsync = ref.watch(bookNotesControllerProvider(widget.book));

    Widget filterRow() => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: [
              for (final filter in ReadingCatalogNoteFilter.values) ...[
                ChoiceChip(
                  key: ValueKey('catalog-note-filter-${filter.name}'),
                  selected: _noteFilter == filter,
                  showCheckmark: !isEInk,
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
                  side: isEInk
                      ? const BorderSide(color: Colors.black, width: 1.2)
                      : null,
                  labelStyle: isEInk
                      ? TextStyle(
                          color: _noteFilter == filter
                              ? Colors.white
                              : Colors.black,
                          fontWeight: _noteFilter == filter
                              ? FontWeight.w600
                              : FontWeight.w500,
                        )
                      : null,
                  label: Text(switch (filter) {
                    ReadingCatalogNoteFilter.all => l.readingCatalogFilterAll,
                    ReadingCatalogNoteFilter.ideas =>
                      l.readingCatalogFilterIdeas,
                    ReadingCatalogNoteFilter.highlights =>
                      l.readingCatalogFilterHighlights,
                    ReadingCatalogNoteFilter.bookmarks =>
                      l.readingCatalogFilterBookmarks,
                  }),
                  onSelected: (_) => setState(() => _noteFilter = filter),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        filterRow(),
        Expanded(
          child: _noteFilter == ReadingCatalogNoteFilter.bookmarks
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: BookmarkWidget(
                    epubPlayerKey: widget.epubPlayerKey,
                    onNavigate: () {
                      widget.hideAppBarAndBottomBar(false);
                      widget.onClose();
                    },
                  ),
                )
              : notesAsync.when(
                  data: (state) {
                    final filtered = state.allNotes.where((BookNote note) {
                      if (note.type == 'bookmark') {
                        return _noteFilter == ReadingCatalogNoteFilter.all;
                      }
                      final hasIdea =
                          note.readerNote?.trim().isNotEmpty == true;
                      return switch (_noteFilter) {
                        ReadingCatalogNoteFilter.all => true,
                        ReadingCatalogNoteFilter.ideas => hasIdea,
                        ReadingCatalogNoteFilter.highlights => !hasIdea,
                        ReadingCatalogNoteFilter.bookmarks => false,
                      };
                    }).toList(growable: false);

                    if (filtered.isEmpty) {
                      return Center(
                        child: Text(
                          l.noBookmarks,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                        ),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final note = filtered[index];
                        return BookNoteTile(
                          note: note,
                          onTap: () => _jumpToCfi(note.cfi),
                        );
                      },
                    );
                  },
                  loading: () => Center(
                    child: isEInk
                        ? const Text(
                            'Loading...',
                            style: TextStyle(color: Colors.black),
                          )
                        : const CircularProgressIndicator(),
                  ),
                  error: (err, _) => Center(child: Text('$err')),
                ),
        ),
      ],
    );
  }
}
