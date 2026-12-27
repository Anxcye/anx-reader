import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import '../anx_ui.dart';
import '../cover.dart';
import '../home_layouts.dart';
import '../l10n/generated/strings.dart';
import '../widgets/theme.dart' show type, AnxTween;
import 'design.dart';
import 'shelf_components.dart';
import 'study.dart';

class ShelfPage extends StatefulWidget {
  const ShelfPage({
    required this.openBook,
    required this.show,
    required this.active,
    this.floatingBar = false,
    super.key,
  });
  final bool active, floatingBar;
  final ValueChanged<int> openBook;
  final ValueChanged<PreviewSheet> show;
  @override
  State<ShelfPage> createState() => _ShelfPageState();
}

class _ShelfPageState extends State<ShelfPage> {
  int? filter;
  String query = '';
  int cursor = 0;
  bool searching = false;
  final _scroll = ScrollController();
  final _shortcuts = FocusNode();
  int _searchSession = 0;

  @override
  void didUpdateWidget(ShelfPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.active) _shortcuts.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _shortcuts.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void search(bool enabled) {
    if (!widget.active) return;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (enabled) {
      _searchSession++;
    } else {
      _shortcuts.requestFocus();
    }
    setState(() {
      searching = enabled;
      cursor = 0;
      query = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final d = PageScope.of(context);
    final l = Strings.of(context);
    final tags = l.tagNames.split(',');
    final titles = '${l.books},${l.sampleTitles}'.split(',');
    final authors = '${l.authors},${l.sampleAuthors}'.split(',');
    final filters = [l.doneFilter, l.readingFilter, l.unread];
    final needle = query.toLowerCase().trim();
    final matches =
        d.library.where((i) {
          final progress = d.readings[i];
          final status = progress == 100
              ? 0
              : progress == 0
              ? 2
              : 1;
          final note = i == 0 ? l.sampleSentence : '';
          return (filter == null || status == filter) &&
              (d.tags.isEmpty || d.tags.contains(i % tags.length)) &&
              '${titles[i]} ${authors[i]} $note'.toLowerCase().contains(needle);
        }).toList()..sort((a, b) {
          final order = switch (d.sort) {
            0 => titles[a].compareTo(titles[b]),
            1 => authors[a].compareTo(authors[b]),
            2 => d.readOrder.indexOf(b).compareTo(d.readOrder.indexOf(a)),
            3 => d.readings[a].compareTo(d.readings[b]),
            _ => d.library.indexOf(b).compareTo(d.library.indexOf(a)),
          };
          return order == 0
              ? a.compareTo(b)
              : d.ascending
              ? order
              : -order;
        });

    void choose() {
      if (matches.isNotEmpty) {
        widget.openBook(matches[cursor.clamp(0, matches.length - 1)]);
      }
    }

    KeyEventResult handleKey(FocusNode node, KeyEvent e) {
      if (e is KeyUpEvent) return KeyEventResult.ignored;
      if (e.logicalKey == LogicalKeyboardKey.escape) {
        search(false);
        return KeyEventResult.handled;
      }
      final direction = e.logicalKey == LogicalKeyboardKey.arrowDown
          ? 1
          : e.logicalKey == LogicalKeyboardKey.arrowUp
          ? -1
          : 0;
      if (direction == 0 || matches.isEmpty) return KeyEventResult.ignored;
      setState(() => cursor = (cursor + direction) % matches.length);
      if (_scroll.hasClients) {
        final offset =
            (cursor * 94.0 - _scroll.position.viewportDimension / 2 + 47).clamp(
              0.0,
              _scroll.position.maxScrollExtent,
            );
        if (s.motion) {
          _scroll.animateTo(
            offset,
            duration: const Duration(milliseconds: 145),
            curve: Curves.easeOut,
          );
        } else {
          _scroll.jumpTo(offset);
        }
      }
      return KeyEventResult.handled;
    }

    Widget chip(String label, bool selected, VoidCallback tap) => AnxPress(
      label: label,
      selected: selected,
      onTap: tap,
      child: s.study != null
          ? Padding(
              padding: const EdgeInsetsDirectional.only(end: 20),
              child: AnxTween(
                selected ? 1 : 0,
                (t) => Container(
                  height: 43,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 1.8,
                        color: s.accent.withValues(alpha: t),
                      ),
                    ),
                  ),
                  child: Text(
                    label,
                    style: type(
                      14,
                      weight: (500 + 170 * t).round(),
                      color: Color.lerp(s.secondary, s.accent, t),
                    ),
                  ),
                ),
              ),
            )
          : Padding(
              padding: const EdgeInsetsDirectional.only(end: 7),
              child: AnxTween(
                selected ? 1 : 0,
                (t) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Color.lerp(s.panel, s.accent, t),
                    borderRadius: s.corners(17, scale: .8),
                    border: Border.all(color: Color.lerp(s.line, s.accent, t)!),
                  ),
                  child: Text(
                    label,
                    style: type(
                      13,
                      color: Color.lerp(s.text, s.onAccent, t),
                      weight: 600,
                    ),
                  ),
                ),
              ),
            ),
    );
    final bar = Padding(
      padding: EdgeInsets.fromLTRB(
        d.margin,
        s.study == null ? 6 : 14,
        d.margin - 8,
        s.study == null ? 5 : 12,
      ),
      child: Row(
        children: [
          if (s.study != null && !searching) ...[
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(l.library, style: s.heading(s.paper ? 34 : 32)),
                    const SizedBox(width: 9),
                    Text(
                      '${matches.length}',
                      style: type(15, color: s.secondary, weight: 500),
                    ),
                  ],
                ),
              ),
            ),
            PageAction(AnxGlyph.search, l.search, () => search(true)),
          ] else
            Expanded(
              child: searching
                  ? AnxSearchField(
                      key: ValueKey(_searchSession),
                      autofocus: true,
                      query: query,
                      hint: l.shelfSearch,
                      clearLabel: l.clear,
                      onKeyEvent: handleKey,
                      onSubmitted: choose,
                      onChanged: (v) => setState(() {
                        query = v;
                        cursor = 0;
                        if (_scroll.hasClients) _scroll.jumpTo(0);
                      }),
                    )
                  : AnxPress(
                      label: l.search,
                      onTap: () => search(true),
                      child: Container(
                        height: 43,
                        decoration: BoxDecoration(
                          color: s.panel,
                          border: Border.all(color: s.line),
                          borderRadius: s.corners(22),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        child: Row(
                          children: [
                            AnxLineIcon(
                              AnxGlyph.search,
                              size: 19,
                              color: s.secondary,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                l.shelfSearch,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: type(14, color: s.secondary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          const SizedBox(width: 5),
          if (searching)
            PageAction(AnxGlyph.close, l.closeSearch, () => search(false))
          else ...[
            PageAction(
              AnxGlyph.refresh,
              l.webDav,
              () => AnxToaster.of(
                context,
              ).show(l.syncPreview, icon: AnxGlyph.cloudDone, id: 'sync'),
            ),
            PageAction(
              AnxGlyph.add,
              l.importPreview,
              () => widget.show(PreviewSheet.importBook),
            ),
            SortMenu(
              field: d.sort,
              ascending: d.ascending,
              onField: (i) => d.change(() => d.sort = i),
              onDirection: (v) => d.change(() => d.ascending = v),
              anchor: (_, open) => PageAction(AnxGlyph.sort, l.sort, open),
            ),
          ],
        ],
      ),
    );
    final filterItems = [
      for (final (i, name) in filters.indexed)
        chip(
          name,
          filter == i,
          () => setState(() {
            filter = filter == i ? null : i;
            cursor = 0;
          }),
        ),
      for (final id in d.tags)
        chip(tags[id], true, () => d.change(() => d.tags.remove(id))),
    ];
    final tagButton = PageAction(
      AnxGlyph.tag,
      l.filterTags,
      () => widget.show(PreviewSheet.tags),
      active: d.tags.isNotEmpty,
    );
    final list = searching || !d.grid;
    final featured =
        s.luminous &&
        !list &&
        matches.length > 1 &&
        filter == null &&
        d.tags.isEmpty &&
        d.sort == 2 &&
        !d.ascending &&
        matches.first == d.readOrder.first;

    final tiles = [
      for (final (i, id) in matches.skip(featured ? 1 : 0).indexed)
        BookTile(
          key: ValueKey(id),
          index: id,
          list: list,
          highlighted: searching && cursor == i,
          onTap: () => widget.openBook(id),
        ),
    ];
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
            search(true),
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            search(true),
      },
      child: Focus(
        focusNode: _shortcuts,
        autofocus: widget.active,
        canRequestFocus: widget.active,
        descendantsAreFocusable: widget.active,
        child: Column(
          children: [
            bar,
            if (s.study == null)
              BookshelfFilterBar(
                height: 52,
                filters: filterItems,
                tags: tagButton,
              )
            else
              Padding(
                padding: EdgeInsets.fromLTRB(d.margin, 0, d.margin - 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            chip(
                              l.all,
                              filter == null,
                              () => setState(() {
                                filter = null;
                                cursor = 0;
                              }),
                            ),
                            ...filterItems,
                          ],
                        ),
                      ),
                    ),
                    tagButton,
                  ],
                ),
              ),
            Expanded(
              child: matches.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            Text(
                              l.emptyShelf,
                              style: type(16, color: s.secondary),
                            ),
                            const SizedBox(height: 18),
                            AnxButton(
                              label: l.resetFilters,
                              onTap: () {
                                filter = null;
                                query = '';
                                cursor = 0;
                                d.change(d.tags.clear);
                              },
                            ),
                          ],
                        ),
                      ),
                    )
                  : list
                  ? ListView(
                      controller: _scroll,
                      padding: EdgeInsets.fromLTRB(
                        d.margin - 8,
                        0,
                        d.margin - 8,
                        widget.floatingBar ? 90 : 0,
                      ),
                      itemExtent: 94,
                      children: tiles,
                    )
                  : BookshelfGrid(
                      controller: _scroll,
                      leading: featured
                          ? StudyResume(
                              index: matches.first,
                              onTap: () => widget.openBook(matches.first),
                            )
                          : null,
                      coverWidth: s.paper
                          ? 154
                          : s.study != null
                          ? 108
                          : 120,
                      coverAspectRatio: s.study == null ? null : .70,
                      captionHeight: 59,
                      margin: d.margin,
                      spacing: d.gap + (s.study == null ? 5 : 0),
                      rowSpacing: s.study == null
                          ? d.gap + 15
                          : s.airy
                          ? d.gap - 1
                          : d.gap - 8,
                      children: tiles,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class TagFilters extends StatelessWidget {
  const TagFilters({super.key});
  @override
  Widget build(BuildContext context) {
    final d = PageScope.of(context);
    return Column(
      children: [
        for (final (i, name) in Strings.of(context).tagNames.split(',').indexed)
          AnxChoiceRow(
            label: name,
            selected: d.tags.contains(i),
            onTap: () => d.change(() {
              if (!d.tags.add(i)) d.tags.remove(i);
            }),
          ),
      ],
    );
  }
}

class SampleImport extends StatefulWidget {
  const SampleImport({required this.onSelect, super.key});
  final ValueChanged<int> onSelect;

  @override
  State<SampleImport> createState() => _SampleImportState();
}

class _SampleImportState extends State<SampleImport> {
  static const books = [9, 10, 11];
  int? selected;

  @override
  Widget build(BuildContext context) {
    final d = PageScope.of(context);
    final l = Strings.of(context);
    selected ??= books
        .indexWhere((id) => !d.library.contains(id))
        .clamp(0, books.length - 1);
    final id = books[selected!];
    final imported = d.library.contains(id);
    return Column(
      children: [
        SizedBox(
          height: (MediaQuery.sizeOf(context).height * .29).clamp(176.0, 258.0),
          child: CoverStrip(
            books: books,
            index: selected!,
            onChanged: (i) => setState(() => selected = i),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: AnxButton(
            label: imported ? l.imported : l.importBook,
            glyph: imported ? AnxGlyph.check : AnxGlyph.add,
            style: imported ? AnxButtonStyle.secondary : AnxButtonStyle.filled,
            onTap: imported ? null : () => widget.onSelect(id),
          ),
        ),
      ],
    );
  }
}

class BookTile extends StatelessWidget {
  const BookTile({
    required this.index,
    required this.onTap,
    required this.list,
    required this.highlighted,
    super.key,
  });
  final bool list, highlighted;
  final int index;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final d = PageScope.of(context);
    final l = Strings.of(context);
    final name = bookTitle(l, index);
    final pct = d.readings[index];
    final info = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: s.study == null
              ? type(14, weight: 660, color: s.text)
              : s
                    .heading(s.paper ? 16 : 14, weight: s.paper ? 700 : 630)
                    .copyWith(letterSpacing: 0),
        ),
        const SizedBox(height: 3),
        Row(
          children: [
            Expanded(
              child: Text(
                d.authors ? bookAuthor(l, index) : '',
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: type(11, color: s.secondary),
              ),
            ),
            if (d.progress)
              Text('$pct%', style: type(11, color: s.secondary, weight: 560)),
          ],
        ),
      ],
    );
    final cover = Stack(
      children: [
        BookJacket(index),
        if (d.saved.contains(index))
          PositionedDirectional(
            top: 0,
            end: list ? 5 : 9,
            child: CustomPaint(
              size: list ? const Size(7, 8) : const Size(12, 15),
              painter: _Ribbon(s.ink ? s.text : const Color(0xffffd896)),
            ),
          ),
      ],
    );
    return AnxPress(
      label: '$name · $pct%',
      onTap: onTap,
      selected: highlighted,
      child: list
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: highlighted ? s.wash : null,
                borderRadius: s.corners(18),
                border: highlighted ? Border.all(color: s.accent) : null,
              ),
              child: Row(
                children: [
                  SizedBox(width: 52, child: cover),
                  const SizedBox(width: 16),
                  Expanded(child: info),
                  const SizedBox(width: 16),
                  AnxLineIcon(AnxGlyph.right, size: 17, color: s.secondary),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.bottomCenter,
                    child: cover,
                  ),
                ),
                const SizedBox(height: 7),
                SizedBox(
                  height: 52,
                  child: LayoutBuilder(
                    builder: (context, box) => FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.topStart,
                      child: SizedBox(width: box.maxWidth, child: info),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _Ribbon extends CustomPainter {
  const _Ribbon(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size size) => c.drawPath(
    Path()
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width / 2, size.height - 5)
      ..lineTo(0, size.height)
      ..close(),
    Paint()..color = color,
  );
  @override
  bool shouldRepaint(_Ribbon old) => old.color != color;
}

class BookDetails extends StatefulWidget {
  const BookDetails({
    required this.index,
    required this.close,
    required this.onSaved,
    super.key,
  });
  final void Function(int index, int old, int previous) onSaved;
  final int index;
  final VoidCallback close;
  @override
  State<BookDetails> createState() => _BookDetailsState();
}

class _BookDetailsState extends State<BookDetails> {
  int? value;
  @override
  Widget build(BuildContext context) {
    final d = PageScope.of(context);
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    final i = widget.index;
    final saved = d.saved.contains(i);
    final progress = value ?? d.readings[i];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(width: 64, child: BookJacket(i)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bookTitle(l, i),
                    style: type(18, color: s.text, weight: 700),
                  ),
                  Text(bookAuthor(l, i), style: type(14, color: s.secondary)),
                ],
              ),
            ),
            PageAction(
              saved ? AnxGlyph.bookmarkFilled : AnxGlyph.bookmark,
              saved ? l.removeSaved : l.saveBook,
              () => d.change(() {
                if (saved) {
                  d.saved.remove(i);
                } else {
                  d.saved.add(i);
                }
              }),
              active: saved,
            ),
          ],
        ),
        Subhead(
          l.progress,
          trailing: Text(
            '$progress%',
            style: type(15, weight: 650, color: s.accent),
          ),
        ),
        AnxSlider(
          label: l.adjust,
          value: progress,
          divisions: 100,
          format: (v) => '$v%',
          onChanged: (v) => setState(() => value = v),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: AnxButton(
            label: l.confirm,
            onTap: () {
              final old = d.readings[i];
              if (old != progress) {
                final previous = d.readOrder.indexOf(i);
                d.change(() {
                  d.readings[i] = progress;
                  d.readOrder
                    ..remove(i)
                    ..insert(0, i);
                });
                widget.onSaved(i, old, previous);
              }
              widget.close();
            },
          ),
        ),
        Subhead(l.readingSample),
        Text(
          l.sampleSentence,
          style: type(d.fontSize.toDouble(), color: s.text),
        ),
      ],
    );
  }
}
