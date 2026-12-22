import 'dart:io';
import 'dart:math';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/bookshelf_folder_style.dart';
import 'package:anx_reader/enums/hint_key.dart';
import 'package:anx_reader/enums/sort_field.dart';
import 'package:anx_reader/enums/sort_order.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/tag.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/providers/book_filters.dart';
import 'package:anx_reader/providers/tags.dart';
import 'package:anx_reader/service/book.dart';
import 'package:anx_reader/page/search/search_page.dart';
import 'package:anx_reader/page/settings_page/wireless_transfer.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:anx_reader/utils/env_var.dart';
import 'package:anx_reader/utils/get_path/get_temp_dir.dart';
import 'package:anx_reader/utils/color/hash_color.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/widgets/ai/global_ai_sheet.dart';
import 'package:anx_reader/widgets/bookshelf/book_bottom_sheet.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/bookshelf/book_folder.dart';
import 'package:anx_reader/widgets/bookshelf/sync_button.dart';
import 'package:anx_reader/widgets/common/container/filled_container.dart';
import 'package:anx_reader/widgets/common/progressive_sheet.dart';
import 'package:anx_reader/widgets/common/tag_chip.dart';
import 'package:anx_reader/widgets/hint/hint_banner.dart';
import 'package:anx_reader/widgets/common/anx_segmented_button.dart';
import 'package:anx_reader/widgets/tips/bookshelf_tips.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_reorderable_grid_view/widgets/custom_draggable.dart';
import 'package:flutter_reorderable_grid_view/widgets/reorderable_builder.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsx_plus/iconsx_plus.dart';
import 'package:path/path.dart' as p;

class BookshelfPage extends ConsumerStatefulWidget {
  const BookshelfPage({super.key, this.controller});
  final ScrollController? controller;

  @override
  ConsumerState<BookshelfPage> createState() => BookshelfPageState();
}

class BookshelfPageState extends ConsumerState<BookshelfPage>
    with AutomaticKeepAliveClientMixin {
  late final bool _ownsScrollController = widget.controller == null;
  late final ScrollController _scrollController =
      widget.controller ?? ScrollController();
  final PageController _heroPageController = PageController();
  final _gridViewKey = GlobalKey();
  bool _dragging = false;
  bool _heroCollapsed = false;
  Offset? _dragStartPosition;
  double _dragMaxDistance = 0;
  Book? _activeDragBook;
  final GlobalKey _tagButtonKey = GlobalKey();
  final TextEditingController _editTagController = TextEditingController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    if (_ownsScrollController) {
      _scrollController.dispose();
    }
    _heroPageController.dispose();
    _editTagController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (Prefs().isEInkMode || !_scrollController.hasClients) return;
    final offset = _scrollController.offset;
    if (!_heroCollapsed && offset > 64) {
      setState(() => _heroCollapsed = true);
    } else if (_heroCollapsed && offset < 12) {
      setState(() => _heroCollapsed = false);
    }
  }

  Future<void> _openBookshelfDisplaySheet(BuildContext context) async {
    final l10n = L10n.of(context);
    final isZh =
        Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
    await showProgressiveSheet<void>(
      context: context,
      title: isZh ? '书架显示' : 'Bookshelf Display',
      initialDetent: SheetDetent.half,
      halfFraction: 0.48,
      fullFraction: 0.78,
      showBuiltInChrome: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final tokens = AnxEditorialTokens.of(sheetContext);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${l10n.settingsBookshelfCoverWidth} · ${Prefs().bookCoverWidth.toStringAsFixed(0)}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                  Slider(
                    key: const ValueKey('bookshelf-cover-width-slider'),
                    value: Prefs().bookCoverWidth.clamp(80.0, 260.0),
                    min: 80,
                    max: 260,
                    divisions: 18,
                    onChanged: (value) {
                      Prefs().bookCoverWidth = value;
                      setSheetState(() {});
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.settingsBookshelfFolderStyle,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  AnxSegmentedButton<BookshelfFolderStyle>(
                    segments: [
                      SegmentButtonItem(
                        label: l10n.settingsBookshelfFolderStyleOverlap,
                        value: BookshelfFolderStyle.stacked,
                        icon: const Icon(Icons.layers),
                      ),
                      SegmentButtonItem(
                        label: l10n.settingsBookshelfFolderStyleGrid,
                        value: BookshelfFolderStyle.grid2x2,
                        icon: const Icon(Icons.grid_view),
                      ),
                    ],
                    selected: {Prefs().bookshelfFolderStyle},
                    onSelectionChanged: (value) {
                      Prefs().bookshelfFolderStyle = value.first;
                      setSheetState(() {});
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.settingsBookshelfDefaultCoverShowTitle),
                    value: Prefs().showBookTitleOnDefaultCover,
                    onChanged: (value) {
                      Prefs().showBookTitleOnDefaultCover = value;
                      setSheetState(() {});
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.settingsBookshelfDefaultCoverShowAuthor),
                    value: Prefs().showAuthorOnDefaultCover,
                    onChanged: (value) {
                      Prefs().showAuthorOnDefaultCover = value;
                      setSheetState(() {});
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<File> _copyToTempFile({
    required String sourcePath,
    required String fileName,
  }) async {
    final tempDir = await getAnxTempDir();
    final targetPath = p.join(tempDir.path, fileName);
    final targetFile = File(targetPath);
    if (await targetFile.exists()) {
      await targetFile.delete();
    }
    return File(sourcePath).copy(targetPath);
  }

  Future<void> _importBook() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: true,
    );

    if (result == null) {
      return;
    }

    List<PlatformFile> files = result.files;
    AnxLog.info('importBook files: ${files.toString()}');
    List<File> fileList = [];
    // FilePicker on Windows will return files with original path,
    // but on Android it will return files with temporary path.
    // So we need to save the files to the temp directory.
    if (!AnxPlatform.isAndroid) {
      fileList = await Future.wait(files.map((file) async {
        return _copyToTempFile(sourcePath: file.path!, fileName: file.name);
      }).toList());
    } else {
      fileList = files.map((file) => File(file.path!)).toList();
    }

    if (!mounted) return;
    importBookList(fileList, context, ref);
  }

  Future<void> _openImportBookSheet(BuildContext context) async {
    final l10n = L10n.of(context);
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    await showProgressiveSheet<void>(
      context: context,
      title: isZh ? '导入书籍' : 'Import Books',
      initialDetent: SheetDetent.half,
      halfFraction: 0.40,
      fullFraction: 0.56,
      showBuiltInChrome: true,
      builder: (sheetContext) {
        final tokens = AnxEditorialTokens.of(sheetContext);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                key: const ValueKey('bookshelf-import-local-btn'),
                minVerticalPadding: tokens.isEInk ? 14 : 8,
                leading: Icon(
                  Icons.folder_open_outlined,
                  color: tokens.accentPrimary,
                ),
                title: Text(isZh ? '从本地文件导入' : 'Import Local Files'),
                subtitle: Text(
                  isZh ? '支持 EPUB / TXT / Markdown' : 'EPUB, TXT, Markdown',
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _importBook();
                },
              ),
              ListTile(
                key: const ValueKey('bookshelf-import-wireless-btn'),
                minVerticalPadding: tokens.isEInk ? 14 : 8,
                leading: Icon(
                  Icons.wifi_rounded,
                  color: tokens.accentPrimary,
                ),
                title: Text(l10n.settingsWirelessTransfer),
                subtitle: Text(
                  isZh ? '同一局域网扫码或浏览器传书' : 'Send via local Wi-Fi browser',
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const WirelessTransferPage(
                        embedded: false,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: tokens.bgSubtle,
                  borderRadius: BorderRadius.circular(tokens.innerCardRadius),
                  border: tokens.isEInk
                      ? Border.all(color: Colors.black, width: 1.0)
                      : null,
                ),
                child: Text(
                  isZh
                      ? '提示：桌面端也可以直接将电子书文件拖入书架窗口。'
                      : 'Tip: On desktop you can also drag & drop book files directly onto the bookshelf.',
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final statusFilter = ref.watch(readingStatusFilterNotifierProvider);
    final selectedTags = ref.watch(tagSelectionProvider);
    final tagsAsync = ref.watch(tagListProvider);
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = tokens.isEInk || Prefs().isEInkMode;

    Widget buildFilterBar() {
      final statusChips = [
        _StatusChip(
          label: L10n.of(context).bookshelfFilterFinished,
          selected: statusFilter == ReadingStatusFilter.finished,
          onTap: () {
            ref
                .read(readingStatusFilterNotifierProvider.notifier)
                .toggle(ReadingStatusFilter.finished);
            ref.read(bookListProvider.notifier).refresh();
          },
        ),
        _StatusChip(
          label: L10n.of(context).bookshelfFilterReading,
          selected: statusFilter == ReadingStatusFilter.reading,
          onTap: () {
            ref
                .read(readingStatusFilterNotifierProvider.notifier)
                .toggle(ReadingStatusFilter.reading);
            ref.read(bookListProvider.notifier).refresh();
          },
        ),
        _StatusChip(
          label: L10n.of(context).bookshelfFilterNotStarted,
          selected: statusFilter == ReadingStatusFilter.notStarted,
          onTap: () {
            ref
                .read(readingStatusFilterNotifierProvider.notifier)
                .toggle(ReadingStatusFilter.notStarted);
            ref.read(bookListProvider.notifier).refresh();
          },
        ),
      ];

      Future<void> showTagEditDialog(Tag tag) async {
        await TagChip.showEditDialog(
          context: context,
          initialName: tag.name,
          initialColor: tag.color ?? hashColor(tag.name),
          onRename: (newName) async {
            await ref
                .read(tagListProvider.notifier)
                .updateTag(tag.id, newName: newName);
            ref.read(bookListProvider.notifier).refresh();
          },
          onColorChange: (color) async {
            await ref
                .read(tagListProvider.notifier)
                .updateTag(tag.id, color: color);
            ref.read(bookListProvider.notifier).refresh();
          },
          onDelete: () async {
            await ref.read(tagListProvider.notifier).deleteTag(tag.id);
            if (selectedTags.contains(tag.id)) {
              ref.read(tagSelectionProvider.notifier).toggle(tag.id);
            }
            ref.read(bookListProvider.notifier).refresh();
          },
        );
      }

      Future<void> showTagMenu() async {
        final tags = tagsAsync.when(
          data: (value) => value,
          loading: () => const <Tag>[],
          error: (_, __) => const <Tag>[],
        );

        if (!context.mounted) return;

        final renderBox =
            _tagButtonKey.currentContext?.findRenderObject() as RenderBox?;
        final overlay =
            Overlay.of(context).context.findRenderObject() as RenderBox?;
        if (renderBox == null || overlay == null) return;

        final position = RelativeRect.fromRect(
          Rect.fromPoints(
            renderBox.localToGlobal(Offset.zero, ancestor: overlay),
            renderBox.localToGlobal(
              renderBox.size.bottomRight(Offset.zero),
              ancestor: overlay,
            ),
          ),
          Offset.zero & overlay.size,
        );

        final liveSelected = {...selectedTags};

        final boxMaxWidth = max(MediaQuery.of(context).size.width * 0.8, 500.0);

        await showMenu<int>(
          color: Colors.transparent,
          shadowColor: Colors.transparent,
          context: context,
          position: position,
          constraints: BoxConstraints(maxHeight: 360, maxWidth: boxMaxWidth),
          items: [
            PopupMenuItem<int>(
              enabled: false,
              padding: EdgeInsets.zero,
              child: Align(
                alignment: Alignment.topRight,
                child: FilledContainer(
                  constraints:
                      BoxConstraints(maxHeight: 340, maxWidth: boxMaxWidth),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  child: StatefulBuilder(
                    builder: (context, setStateMenu) {
                      return SingleChildScrollView(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (tags.isEmpty)
                              Text(
                                L10n.of(context).tagsEmptyHint,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            // "No tag" virtual option - only show when there are tags
                            if (tags.isNotEmpty)
                              TagChip(
                                label: L10n.of(context).noTagFilter,
                                color: Colors.grey,
                                selected: liveSelected.contains(kNoTagFilterId),
                                onTap: () {
                                  setStateMenu(() {
                                    if (liveSelected.contains(kNoTagFilterId)) {
                                      liveSelected.remove(kNoTagFilterId);
                                    } else {
                                      // Mutual exclusion: clear other tags when selecting "no tag"
                                      liveSelected.clear();
                                      liveSelected.add(kNoTagFilterId);
                                    }
                                  });
                                  ref
                                      .read(tagSelectionProvider.notifier)
                                      .toggle(kNoTagFilterId);
                                  ref.read(bookListProvider.notifier).refresh();
                                },
                                dense: false,
                              ),
                            for (final tag in tags)
                              TagChip(
                                label: tag.name,
                                color: tag.color,
                                selected: liveSelected.contains(tag.id),
                                onTap: () {
                                  setStateMenu(() {
                                    if (liveSelected.contains(tag.id)) {
                                      liveSelected.remove(tag.id);
                                    } else {
                                      // Mutual exclusion: clear "no tag" when selecting a regular tag
                                      liveSelected.remove(kNoTagFilterId);
                                      liveSelected.add(tag.id);
                                    }
                                  });
                                  ref
                                      .read(tagSelectionProvider.notifier)
                                      .toggle(tag.id);
                                  ref.read(bookListProvider.notifier).refresh();
                                },
                                onLongPress: () {
                                  Navigator.of(context).pop();
                                  Future.microtask(
                                      () => showTagEditDialog(tag));
                                },
                                dense: false,
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        );
      }

      final selectedTagWidgets = tagsAsync.when(
        data: (tags) {
          final tagMap = {for (final t in tags) t.id: t};
          final List<Widget> chips = [];

          // Display "no tag" chip
          if (selectedTags.contains(kNoTagFilterId)) {
            chips.add(Padding(
              padding: const EdgeInsets.only(left: 8),
              child: TagChip(
                label: L10n.of(context).noTagFilter,
                color: Colors.grey,
                selected: true,
                onTap: () {
                  ref
                      .read(tagSelectionProvider.notifier)
                      .toggle(kNoTagFilterId);
                  ref.read(bookListProvider.notifier).refresh();
                },
                dense: true,
              ),
            ));
          }

          // Display regular tag chips
          chips.addAll(selectedTags
              .where((id) => id != kNoTagFilterId)
              .map((id) => tagMap[id])
              .whereType<Tag>()
              .map((tag) => Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: TagChip(
                      label: tag.name,
                      color: tag.color,
                      selected: true,
                      onTap: () {
                        ref.read(tagSelectionProvider.notifier).toggle(tag.id);
                        ref.read(bookListProvider.notifier).refresh();
                      },
                      dense: true,
                    ),
                  )));

          return Row(children: chips);
        },
        loading: () => const SizedBox.shrink(),
        error: (_, __) => const SizedBox.shrink(),
      );

      return ConstrainedBox(
        constraints: BoxConstraints(minHeight: isEInk ? 56 : 44),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
          child: Row(
          children: [
            const SizedBox(width: 8),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ...statusChips,
                    selectedTagWidgets,
                  ],
                ),
              ),
            ),
            IconButton(
              key: _tagButtonKey,
              icon: const Icon(EvaIcons.pricetags_outline, size: 22),
              tooltip: L10n.of(context).bookshelfFilterTagsTooltip,
              onPressed: showTagMenu,
            ),
            IconButton(
              key: const ValueKey('bookshelf-display-sheet-btn'),
              icon: const Icon(Icons.grid_view_outlined, size: 21),
              tooltip: Localizations.localeOf(context)
                      .languageCode
                      .toLowerCase()
                      .startsWith('zh')
                  ? '书架显示'
                  : 'Bookshelf Display',
              onPressed: () => _openBookshelfDisplaySheet(context),
            ),
          ],
        ),
        ),
      );
    }

    List<int> lockedIndices = [];

    Widget buildBookshelfBody = ref.watch(bookListProvider).when(
          data: (books) {
            lockedIndices = [];
            for (int i = 0; i < books.length; i++) {
              // folder can't be dragged
              if (books[i].length != 1) {
                lockedIndices.add(i);
              }
            }
            final heroBooks = books
                .expand((group) => group)
                .where((b) =>
                    !b.isDeleted &&
                    b.readingPercentage > 0 &&
                    b.readingPercentage < 1.0)
                .toList()
              ..sort((a, b) => b.updateTime.compareTo(a.updateTime));
            final recentHeroBooks = heroBooks.take(3).toList(growable: false);

            return Column(
              children: [
                if (recentHeroBooks.isNotEmpty)
                  AnimatedCrossFade(
                    duration: isEInk
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    crossFadeState: _heroCollapsed && !isEInk
                        ? CrossFadeState.showSecond
                        : CrossFadeState.showFirst,
                    firstChild: _ContinueReadingHeroCarousel(
                      key: const ValueKey('bookshelf-continue-reading-hero'),
                      books: recentHeroBooks,
                      controller: _heroPageController,
                      tokens: tokens,
                      onOpenBook: (book) =>
                          pushToReadingPage(ref, context, book),
                    ),
                    secondChild: const SizedBox.shrink(),
                  ),
                Expanded(
                  child: books.isEmpty
                      ? const Center(child: BookshelfTips())
                      : AnimatedBuilder(
                          animation: Prefs(),
                          builder: (context, _) {
                            final coverWidth =
                                Prefs().bookCoverWidth.clamp(80.0, 260.0);
                            return Listener(
                              onPointerDown: (e) {
                                _dragStartPosition = e.position;
                                _dragMaxDistance = 0;
                              },
                              onPointerMove: (e) {
                                final start = _dragStartPosition;
                                if (start != null) {
                                  final d = (e.position - start).distance;
                                  if (d > _dragMaxDistance) {
                                    _dragMaxDistance = d;
                                  }
                                }
                              },
                              child: ReorderableBuilder(
                                // lock all index of books
                                lockedIndices: lockedIndices,
                                enableDraggable: true,
                                longPressDelay:
                                    const Duration(milliseconds: 300),
                                onReorder: (ReorderedListFunction
                                    reorderedListFunction) {},
                                scrollController: _scrollController,
                                onDragStarted: (index) {
                                  if (books[index].length == 1) {
                                    _activeDragBook = books[index].first;
                                    // add other books to lockedIndices
                                    for (int i = 0; i < books.length; i++) {
                                      if (i != index) {
                                        lockedIndices.add(i);
                                      }
                                    }
                                  }
                                },
                                onDragEnd: (index) {
                                  final draggedBook = _activeDragBook;
                                  final moved = _dragMaxDistance;
                                  _activeDragBook = null;
                                  _dragStartPosition = null;
                                  _dragMaxDistance = 0;
                                  // remove all books from lockedIndices
                                  lockedIndices = [];
                                  for (int i = 0; i < books.length; i++) {
                                    if (books[i].length != 1) {
                                      lockedIndices.add(i);
                                    }
                                  }
                                  setState(() {});
                                  if (draggedBook != null && moved < 16.0) {
                                    WidgetsBinding.instance
                                        .addPostFrameCallback((_) {
                                      if (mounted) {
                                        showBookActionSheet(
                                          context,
                                          draggedBook,
                                          ref: ref,
                                        );
                                      }
                                    });
                                  }
                                },
                              children: [
                                ...books.map(
                                  (book) {
                                    final topLevelKey = ValueKey<String>(
                                      book.first.id.toString(),
                                    );
                                    return book.length == 1
                                        ? CustomDraggable(
                                            key: topLevelKey,
                                            data: book.first,
                                            child: BookFolder(books: book),
                                          )
                                        : BookFolder(
                                            key: topLevelKey,
                                            books: book,
                                          );
                                  },
                                ),
                              ],
                              builder: (children) {
                                return LayoutBuilder(
                                    builder: (context, constraints) {
                                  final crossAxisCount = max(
                                    1,
                                    constraints.maxWidth ~/ coverWidth,
                                  );
                                  return Column(
                                    children: [
                                      HintBanner(
                                        icon: const Icon(Icons.copy),
                                        hintKey:
                                            HintKey.dragAndDropToCreateFolder,
                                        margin: const EdgeInsets.fromLTRB(
                                            20, 0, 20, 5),
                                        child: Text(L10n.of(context)
                                            .dragAndDropToCreateFolderHint),
                                      ),
                                      Expanded(
                                        child: GridView(
                                          key: _gridViewKey,
                                          controller: _scrollController,
                                          padding: const EdgeInsets.fromLTRB(
                                              20, 12, 20, 80),
                                          gridDelegate:
                                              SliverGridDelegateWithFixedCrossAxisCount(
                                            crossAxisCount: crossAxisCount,
                                            childAspectRatio: 1 / 2.1,
                                            mainAxisSpacing: 30,
                                            crossAxisSpacing: 20,
                                          ),
                                          children: children,
                                        ),
                                      ),
                                    ],
                                  );
                                });
                              },
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => Center(child: Text(error.toString())),
        );

    Widget body = Column(
      children: [
        buildFilterBar(),
        Expanded(
          child: DropTarget(
            onDragDone: (detail) async {
              List<File> files = [];
              for (var file in detail.files) {
                files.add(await _copyToTempFile(
                  sourcePath: file.path,
                  fileName: file.name,
                ));
              }
              if (!mounted) return;
              final rootContext = navigatorKey.currentContext;
              if (rootContext == null || !rootContext.mounted) return;
              importBookList(files, rootContext, ref);
              setState(() {
                _dragging = false;
              });
            },
            onDragEntered: (detail) {
              setState(() {
                _dragging = true;
              });
            },
            onDragExited: (detail) {
              setState(() {
                _dragging = false;
              });
            },
            child: Stack(
              children: [
                buildBookshelfBody,
                if (_dragging)
                  Container(
                    color: Theme.of(context).colorScheme.surface.withAlpha(90),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            EvaIcons.arrowhead_down_outline,
                            size: 48,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                          Text(
                            L10n.of(context).bookshelfDragging,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );

    PreferredSizeWidget appBar = AppBar(
      forceMaterialTransparency: true,
      title: Container(
          height: 36,
          constraints: const BoxConstraints(maxWidth: 400),
          child: InkWell(
            borderRadius: BorderRadius.circular(tokens.isEInk ? 0 : 12),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const SearchPage(),
                ),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: tokens.isEInk ? Colors.white : tokens.bgSubtle,
                borderRadius: BorderRadius.circular(tokens.isEInk ? 0 : 12),
                border: Border.all(
                  color: tokens.isEInk
                      ? Colors.black
                      : tokens.borderHairline,
                  width: tokens.isEInk ? 1.2 : 0.8,
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.search, color: tokens.textSecondary, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(L10n.of(context).searchBooksOrNotes,
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: tokens.textSecondary),
                        overflow: TextOverflow.ellipsis),
                  )
                ],
              ),
            ),
          )),
      actions: [
        const SyncButton(),
        IconButton(
          key: const ValueKey('bookshelf-import-btn'),
          tooltip: Localizations.localeOf(context)
                  .languageCode
                  .toLowerCase()
                  .startsWith('zh')
              ? '导入书籍'
              : 'Import Books',
          icon: const Icon(Icons.add),
          onPressed: () => _openImportBookSheet(context),
        ),
        if (EnvVar.enableAIFeature && Prefs().bottomNavigatorShowAI)
          IconButton(
            key: const ValueKey('bookshelf-global-ai-btn'),
            tooltip: L10n.of(context).navBarAI,
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: () => openGlobalAiProgressiveSheet(context),
          ),
        IconButton(
            tooltip: Localizations.localeOf(context)
                    .languageCode
                    .toLowerCase()
                    .startsWith('zh')
                ? '排序'
                : 'Sort',
            icon: const Icon(Icons.sort),
            onPressed: () {
              showMenu(
                context: context,
                position: RelativeRect.fromLTRB(
                  MediaQuery.of(context).size.width,
                  MediaQuery.of(context).padding.top + kToolbarHeight,
                  0.0,
                  0.0,
                ),
                items: [
                  for (var sortField in SortFieldEnum.values)
                    PopupMenuItem(
                        child: Text(
                          sortField.getL10n(context),
                          style: TextStyle(
                            color: sortField == Prefs().sortField
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        onTap: () {
                          Prefs().sortField = sortField;
                          ref.read(bookListProvider.notifier).refresh();
                        }),
                  PopupMenuItem(
                    enabled: false,
                    child: StatefulBuilder(builder: (_, setState) {
                      return Row(
                        children: [
                          Expanded(
                            child: AnxSegmentedButton<SortOrderEnum>(
                              onSelectionChanged: (value) {
                                Prefs().sortOrder = value.first;
                                ref.read(bookListProvider.notifier).refresh();
                                setState(() {});
                              },
                              segments: SortOrderEnum.values
                                  .map(
                                    (e) => SegmentButtonItem(
                                      value: e,
                                      label: e.getL10n(
                                          navigatorKey.currentContext!),
                                    ),
                                  )
                                  .toList(),
                              selected: {Prefs().sortOrder},
                            ),
                          ),
                        ],
                      );
                    }),
                  )
                ],
              );
            }),
      ],
    );

    return Container(
        decoration: Prefs().eInkMode
            ? null
            : BoxDecoration(
                gradient: RadialGradient(
                  tileMode: TileMode.clamp,
                  center: Alignment.topRight,
                  radius: 1,
                  colors: [
                    Theme.of(context).colorScheme.primary.withAlpha(5),
                    Theme.of(context).scaffoldBackgroundColor,
                  ],
                ),
              ),
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: appBar,
          body: body,
        ));
  }
}

class _ContinueReadingHeroCarousel extends StatefulWidget {
  const _ContinueReadingHeroCarousel({
    super.key,
    required this.books,
    required this.controller,
    required this.tokens,
    required this.onOpenBook,
  });

  final List<Book> books;
  final PageController controller;
  final AnxEditorialTokens tokens;
  final ValueChanged<Book> onOpenBook;

  @override
  State<_ContinueReadingHeroCarousel> createState() =>
      _ContinueReadingHeroCarouselState();
}

class _ContinueReadingHeroCarouselState
    extends State<_ContinueReadingHeroCarousel> {
  int _pageIndex = 0;

  @override
  void didUpdateWidget(covariant _ContinueReadingHeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.books.isNotEmpty && _pageIndex >= widget.books.length) {
      _pageIndex = widget.books.length - 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.controller.hasClients) {
          widget.controller.jumpToPage(_pageIndex);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final isEInk = tokens.isEInk;
    final isZh =
        Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
    final hasMultiple = widget.books.length > 1;
    final currentPage = _pageIndex.clamp(0, widget.books.length - 1);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: isEInk ? 128 : 118,
            child: PageView.builder(
              controller: widget.controller,
              physics: isEInk ? const NeverScrollableScrollPhysics() : null,
              itemCount: widget.books.length,
              onPageChanged: (index) => setState(() => _pageIndex = index),
              itemBuilder: (context, index) {
                final book = widget.books[index];
                final pct =
                    (book.readingPercentage * 100).clamp(0.0, 100.0);
                final kicker = book.author.trim().isNotEmpty
                    ? '${isZh ? '继续阅读' : 'Continue Reading'} · ${book.author.trim()}'
                    : (isZh ? '继续阅读' : 'Continue Reading');
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isEInk ? Colors.white : tokens.bgSurface,
                    borderRadius: BorderRadius.circular(tokens.cardRadius),
                    border: Border.all(
                      color: isEInk ? Colors.black : tokens.borderHairline,
                      width: isEInk ? 1.5 : tokens.borderWidth,
                    ),
                  ),
                  child: Row(
                    children: [
                      BookCover(
                        book: book,
                        width: 52,
                        height: 76,
                        radius: isEInk ? 0 : 6,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              kicker,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: tokens.accentPrimary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              book.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: tokens.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      isEInk ? 0 : 999,
                                    ),
                                    child: LinearProgressIndicator(
                                      value: book.readingPercentage
                                          .clamp(0.0, 1.0),
                                      minHeight: 4,
                                      backgroundColor: tokens.bgSubtle,
                                      color: tokens.accentPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${pct.toStringAsFixed(1)}%',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              isEInk ? Colors.black : tokens.accentPrimary,
                          foregroundColor: isEInk
                              ? Colors.white
                              : Theme.of(context).colorScheme.onPrimary,
                          minimumSize: Size(
                            tokens.minTapTarget,
                            isEInk ? tokens.minTapTarget : 38,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              isEInk ? 0 : 10,
                            ),
                          ),
                        ),
                        onPressed: () => widget.onOpenBook(book),
                        child: Text(isZh ? '续读' : 'Resume'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          if (hasMultiple)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: isEInk
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        IconButton(
                          constraints: BoxConstraints(
                            minWidth: tokens.minTapTarget,
                            minHeight: tokens.minTapTarget,
                          ),
                          onPressed: currentPage > 0
                              ? () => widget.controller.jumpToPage(currentPage - 1)
                              : null,
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Text(
                          '${currentPage + 1}/${widget.books.length}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.black,
                          ),
                        ),
                        IconButton(
                          constraints: BoxConstraints(
                            minWidth: tokens.minTapTarget,
                            minHeight: tokens.minTapTarget,
                          ),
                          onPressed: currentPage < widget.books.length - 1
                              ? () => widget.controller.jumpToPage(currentPage + 1)
                              : null,
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < widget.books.length; i++)
                          Container(
                            width: i == currentPage ? 16 : 6,
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: i == currentPage
                                  ? tokens.accentPrimary
                                  : tokens.textSecondary.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = tokens.isEInk;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        labelPadding: const EdgeInsets.all(0),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        showCheckmark: !isEInk,
        label: Text(
          label,
          style: TextStyle(
            color: isEInk
                ? (selected ? Colors.white : Colors.black)
                : (selected ? tokens.accentPrimary : tokens.textPrimary),
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
        selected: selected,
        onSelected: (_) => onTap(),
        backgroundColor: isEInk ? Colors.white : tokens.bgSubtle,
        selectedColor: isEInk
            ? Colors.black
            : tokens.accentPrimary.withValues(alpha: 0.14),
        side: BorderSide(
          color: isEInk
              ? Colors.black
              : (selected ? tokens.accentPrimary : tokens.borderHairline),
          width: isEInk ? 1.5 : tokens.borderWidth,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(isEInk ? 0 : 999),
        ),
        checkmarkColor: tokens.accentPrimary,
      ),
    );
  }
}
