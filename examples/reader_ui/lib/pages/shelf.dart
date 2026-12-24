import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import '../anx_ui.dart';
import '../cover.dart';
import '../l10n/generated/strings.dart';
import '../widgets/theme.dart' show type, AnxTween;
import 'design.dart';

class ShelfPage extends StatefulWidget {
  const ShelfPage({required this.openBook, required this.showStats, super.key});
  final ValueChanged<int> openBook;
  final VoidCallback showStats;
  @override
  State<ShelfPage> createState() => _ShelfPageState();
}

class _ShelfPageState extends State<ShelfPage> {
  int filter = 0;
  String query = '';
  bool searching = false;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final d = PageScope.of(context);
    final l = Strings.of(context);
    final titles = l.books.split(',');
    final authors = l.authors.split(',');
    final matches = [
      for (final i in [1, 2, 3, 4, 5, 6, 7, 8, 0])
        if ('${titles[i]} ${authors[i]}'.toLowerCase().contains(
              query.toLowerCase().trim(),
            ) &&
            switch (filter) {
              1 => d.readings[i] > 0 && d.readings[i] < 100,
              2 => d.readings[i] == 100,
              3 => d.saved.contains(i),
              _ => true,
            })
          i,
    ];
    final filters = [l.all, l.reading, l.finished, l.saved];
    return ListView(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(d.margin, 2, d.margin, 26),
      children: [
        if (!searching) ...[
          LayoutBuilder(
            builder: (context, box) => Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: _ReadingSpot(onTap: () => widget.openBook(d.current)),
                ),
                if (box.maxWidth >= 680) ...[
                  SizedBox(width: d.gap),
                  SizedBox(
                    width: 218,
                    child: AnxPress(
                      label: l.timeToday,
                      onTap: widget.showStats,
                      child: PagePanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                AnxLineIcon(
                                  AnxGlyph.clock,
                                  color: s.accent,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    l.timeToday,
                                    style: type(14, color: s.secondary),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Text(
                              timeLabel(l, 36),
                              style: type(26, color: s.text, weight: 720),
                            ),
                            const SizedBox(height: 12),
                            ReadingBar(36 / d.goal),
                            const SizedBox(height: 8),
                            Text(
                              '${l.dailyGoal}  ${timeLabel(l, d.goal)}',
                              style: type(12, color: s.secondary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: d.gap),
        ] else ...[
          AnxSearchField(
            autofocus: true,
            query: query,
            hint: l.searchHint,
            clearLabel: l.clear,
            onChanged: (v) => setState(() => query = v),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (i, name) in filters.indexed)
                      AnxPress(
                        label: name,
                        selected: filter == i,
                        onTap: () => setState(() => filter = i),
                        child: Container(
                          constraints: const BoxConstraints(
                            minHeight: 46,
                            minWidth: 44,
                          ),
                          margin: const EdgeInsetsDirectional.only(end: 7),
                          alignment: AlignmentDirectional.centerStart,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                name,
                                style: type(
                                  15,
                                  color: filter == i ? s.text : s.secondary,
                                  weight: filter == i ? 740 : 500,
                                ),
                              ),
                              const SizedBox(height: 5),
                              AnxSizeMark(active: filter == i),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            PageAction(
              searching ? AnxGlyph.close : AnxGlyph.search,
              searching ? l.closeSearch : l.search,
              () {
                _scroll.jumpTo(0);
                setState(() {
                  searching = !searching;
                  query = '';
                });
              },
            ),
            PageAction(
              d.grid ? AnxGlyph.list : AnxGlyph.grid,
              d.grid ? l.viewList : l.viewGrid,
              () => d.change(() => d.grid = !d.grid),
            ),
          ],
        ),
        SizedBox(height: d.gap * .6),
        if (matches.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 44),
            child: Column(
              children: [
                Text(l.emptyShelf, style: type(16, color: s.secondary)),
                const SizedBox(height: 18),
                AnxButton(
                  label: l.resetFilters,
                  onTap: () => setState(() {
                    filter = 0;
                    query = '';
                  }),
                ),
              ],
            ),
          ),
        LayoutBuilder(
          builder: (context, box) {
            final count = d.grid
                ? math
                      .max(2, ((box.maxWidth + d.gap) / (94 + d.gap)).floor())
                      .clamp(2, 6)
                : box.maxWidth >= 720
                ? 2
                : 1;
            final width = (box.maxWidth - d.gap * (count - 1)) / count;
            return Wrap(
              spacing: d.gap,
              runSpacing: d.gap + 5,
              children: [
                for (final i in matches)
                  SizedBox(
                    width: width,
                    child: BookTile(index: i, onTap: () => widget.openBook(i)),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class AnxSizeMark extends StatelessWidget {
  const AnxSizeMark({required this.active, super.key});
  final bool active;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return SizedBox(
      height: 3,
      width: 23,
      child: AnxTween(
        active ? 1 : 0,
        (t) => Center(
          child: Container(
            width: 23 * t,
            decoration: BoxDecoration(
              color: s.accent,
              borderRadius: s.corners(4),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReadingSpot extends StatelessWidget {
  const _ReadingSpot({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final d = PageScope.of(context);
    final l = Strings.of(context);
    final index = d.current;
    final width = MediaQuery.sizeOf(context).width;
    final small = width < 360;
    return AnxPress(
      label: l.resume,
      onTap: onTap,
      radius: 32,
      child: ClipRRect(
        borderRadius: s.corners(32),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _Tide(s.accent, s.ink, s.dark)),
            ),
            Container(
              decoration: BoxDecoration(
                borderRadius: s.corners(32),
                border: s.ink ? Border.all(color: s.text) : null,
              ),
              padding: EdgeInsets.all(small ? 12 : 18),
              child: Row(
                children: [
                  SizedBox(width: small ? 72 : 94, child: BookJacket(index)),
                  SizedBox(width: small ? 13 : 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            AnxLineIcon(
                              AnxGlyph.book,
                              color: s.accent,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                l.resume,
                                style: type(12, weight: 670, color: s.accent),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l.books.split(',')[index],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: type(21, weight: 750, color: s.text),
                        ),
                        if (d.authors)
                          Text(
                            l.authors.split(',')[index],
                            style: type(13, color: s.secondary),
                          ),
                        const SizedBox(height: 13),
                        Row(
                          children: [
                            if (d.progress) ...[
                              Expanded(
                                child: ReadingBar(d.readings[index] / 100),
                              ),
                              const SizedBox(width: 9),
                              Text(
                                '${d.readings[index]}%',
                                style: type(13, weight: 660, color: s.accent),
                              ),
                            ] else
                              const Spacer(),
                            const SizedBox(width: 10),
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: s.accent,
                                borderRadius: s.corners(18, scale: .78),
                              ),
                              child: AnxLineIcon(
                                AnxGlyph.forward,
                                color: s.onAccent,
                                size: 19,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tide extends CustomPainter {
  const _Tide(this.color, this.ink, this.dark);
  final Color color;
  final bool ink, dark;
  @override
  void paint(Canvas c, Size size) {
    if (ink) return;
    final box = Offset.zero & size;
    c.drawRect(
      box,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: dark ? .16 : .13),
            color.withValues(alpha: .04),
          ],
        ).createShader(box),
    );
    final brush = Paint()
      ..color = color.withValues(alpha: .09)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .85;
    for (int i = 0; i < 13; i++) {
      final d = i * 7.0;
      c.drawOval(
        Rect.fromCenter(
          center: Offset(size.width + 40, -15),
          width: 138 + d * 2,
          height: 106 + d,
        ),
        brush,
      );
    }
  }

  @override
  bool shouldRepaint(_Tide old) =>
      old.color != color || old.ink != ink || old.dark != dark;
}

class BookTile extends StatelessWidget {
  const BookTile({required this.index, required this.onTap, super.key});
  final int index;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final d = PageScope.of(context);
    final l = Strings.of(context);
    final name = l.books.split(',')[index];
    final pct = d.readings[index];
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: type(15, weight: 660, color: s.text),
        ),
        if (d.authors)
          Text(
            l.authors.split(',')[index],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: type(12, color: s.secondary),
          ),
        if (d.progress) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: ReadingBar(pct / 100, height: 4)),
              const SizedBox(width: 7),
              Text('$pct%', style: type(11, color: s.secondary, weight: 560)),
            ],
          ),
        ],
      ],
    );
    final cover = Stack(
      children: [
        BookJacket(index),
        if (d.saved.contains(index))
          PositionedDirectional(
            top: 0,
            end: d.grid ? 9 : 5,
            child: CustomPaint(
              size: d.grid ? const Size(12, 15) : const Size(7, 8),
              painter: _Ribbon(s.ink ? s.text : const Color(0xffffd896)),
            ),
          ),
      ],
    );
    return AnxPress(
      label: '$name · $pct%',
      onTap: onTap,
      child: d.grid
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [cover, const SizedBox(height: 10), info],
            )
          : Row(
              children: [
                SizedBox(width: 56, child: cover),
                const SizedBox(width: 16),
                Expanded(child: info),
                const SizedBox(width: 16),
                AnxLineIcon(AnxGlyph.right, size: 17, color: s.secondary),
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
  const BookDetails({required this.index, required this.close, super.key});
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
                    l.books.split(',')[i],
                    style: type(18, color: s.text, weight: 700),
                  ),
                  Text(
                    l.authors.split(',')[i],
                    style: type(14, color: s.secondary),
                  ),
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
              d.change(() {
                d.readings[i] = progress;
                d.current = i;
              });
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
