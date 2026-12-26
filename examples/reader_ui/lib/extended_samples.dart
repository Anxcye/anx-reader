import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show DateFormat;

import 'anx_ui.dart';
import 'l10n/generated/strings.dart';
import 'pages/design.dart';
import 'widgets/theme.dart' show type, readableAccent;

/// A local sandbox. Only the host knows how to open the system picker.
class ExtendedSamples extends StatefulWidget {
  const ExtendedSamples({
    super.key,
    this.pickFiles,
    this.dropBuilder,
    this.extensions,
    this.seed,
  });
  final Future<List<String>> Function()? pickFiles;
  final AnxFileDropBuilder? dropBuilder;
  final List<String>? extensions;
  final Color? seed;
  @override
  State<ExtendedSamples> createState() => _ExtendedSamplesState();
}

class _ExtendedSamplesState extends State<ExtendedSamples> {
  late Color seed = widget.seed ?? AnxColorPicker.swatches[0];
  late final today = DateTime.now();
  late DateTime date = today;
  double committed = .638, rating = 3.5;
  int status = 1, page = 0, chapter = 6;
  bool editing = false, loading = false, heatmap = false;
  Set<int> formats = {0, 2};
  List<int> cards = [0, 1];
  List<String> files = [];
  List<String>? tags;
  final queue = List.generate(80, (i) => [i]);

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return AnxTheme(
      display: s.display,
      dark: s.dark,
      motion: s.motion,
      cornerRadius: s.cornerRadius,
      accentColor: readableAccent(seed, s.dark),
      child: Builder(builder: gallery),
    );
  }

  Widget gallery(BuildContext context) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    final books = l.books.split(',');
    final chapters = l.chapterNames.split(',');

    final states = [l.unread, l.reading, l.finished];
    final modes = [l.digitalBook, l.paperBook, l.audioBook];
    final colorNames = l.colorLabels.split(',');
    final locale = Localizations.localeOf(context).languageCode;
    final dateFormat = DateFormat.yMMMd(locale);

    Widget caption(String text) =>
        Text(text, style: type(13, color: s.secondary, weight: 560));
    Widget section(
      AnxGlyph icon,
      String title,
      List<Widget> children, {
      Widget? action,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PagePanel(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        color: s.liquid ? s.tint(.025) : s.panel,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AnxLineIcon(icon, size: 20, color: s.accent),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    style: type(17, color: s.text, weight: 680),
                  ),
                ),
                if (action != null) action,
              ],
            ),
            for (final child in children) ...[
              const SizedBox(height: 14),
              child,
            ],
          ],
        ),
      ),
    );

    Future<void> showChapters() async {
      final filter = ValueNotifier('');
      final selection = await showAnxSheet<int>(
        context,
        closeLabel: l.close,
        expandLabel: l.expandSheet,
        collapseLabel: l.collapseSheet,
        headerBuilder: (context) => Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
          child: ValueListenableBuilder<String>(
            valueListenable: filter,
            builder: (_, query, _) => AnxSearchField(
              query: query,
              hint: l.searchChapter,
              clearLabel: l.clear,
              onChanged: (text) => filter.value = text,
            ),
          ),
        ),
        sliverBuilder: (context) => ValueListenableBuilder<String>(
          valueListenable: filter,
          builder: (context, search, _) {
            final indexes = [
              for (final (i, name) in chapters.indexed)
                if (name.toLowerCase().contains(search.trim().toLowerCase())) i,
            ];
            if (indexes.isEmpty) {
              return SliverToBoxAdapter(
                child: Center(child: caption(l.noResults)),
              );
            }
            return SliverList.builder(
              itemCount: indexes.length,
              itemBuilder: (context, index) {
                final i = indexes[index];
                return AnxChoiceRow(
                  label: chapters[i],
                  radio: true,
                  selected: i == chapter,
                  onTap: () => Navigator.of(context).pop(i),
                );
              },
            );
          },
        ),
      );
      filter.dispose();
      if (mounted && selection != null) setState(() => chapter = selection);
    }

    int minutes(DateTime day) =>
        (day.day * 17 + day.month * 13 + day.day * day.day) % 62;
    double intensity(DateTime day) => (minutes(day) / 60).clamp(0, 1);
    String dayLabel(DateTime day) =>
        '${dateFormat.format(day)} · ${minutes(day)} ${l.minute}';
    void choose(DateTime day) => setState(() => date = day);
    final read = minutes(date);
    final goal = (read / 45).clamp(0.0, 1.0);
    final labels = [l.dailyGoal, l.readingFormat];
    final split = [(read * .58).round(), (read * .25).round()];
    split.add(read - split[0] - split[1]);
    final metrics = [
      Row(
        children: [
          AnxRing(
            value: goal,
            label: l.dailyGoal,
            child: Text(
              '${(goal * 100).round()}%',
              style: type(17, color: s.accent, weight: 700),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                caption(dateFormat.format(date)),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$read / 45 ${l.minute}',
                    style: type(22, color: s.text, weight: 700),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnxProportions(
            values: split.map((v) => v.toDouble()).toList(),
            label: l.readingFormat,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              for (final (i, mode) in modes.indexed)
                caption('$mode ${split[i]}${l.minute}'),
            ],
          ),
        ],
      ),
    ];

    String queueLabel(List<int> entry) => entry.length > 1
        ? '${l.folder} · ${entry.length}'
        : '${entry.first + 1}   ${books[entry.first % books.length]}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        section(
          AnxGlyph.book,
          l.progress,
          [
            AnxPress(
              label: l.toc,
              onTap: showChapters,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        chapters[chapter],
                        style: type(16, weight: 600, color: s.text),
                      ),
                    ),
                    Text(l.toc, style: type(14, color: s.accent)),
                    AnxLineIcon(AnxGlyph.forward, size: 18, color: s.accent),
                  ],
                ),
              ),
            ),
            AnxContinuousSlider(
              label: l.progress,
              value: committed,
              format: (v) => '${(v * 100).toStringAsFixed(2)}%',
              onChanged: null,
              onChangeEnd: (v) => setState(() => committed = v),
            ),
          ],
          action: Text(
            '${(committed * 100).toStringAsFixed(2)}%',
            style: type(18, color: s.accent, weight: 670),
          ),
        ),
        section(AnxGlyph.edit, l.editBook, [
          AnxTextFormField(
            label: l.bookTitle,
            initialValue: books.first,
            validator: (value) =>
                (value ?? '').trim().isEmpty ? l.requiredTitle : null,
          ),
          AnxDropdown<int>(
            label: l.status,
            closeLabel: l.close,
            options: states.asMap(),
            value: status,
            onChanged: (v) => setState(() => status = v),
          ),
          AnxMultiSegments<int>(
            options: modes.asMap(),
            selected: formats,
            onChanged: (v) => setState(() => formats = v),
          ),
          AnxTagEditor(
            tags: tags ?? l.tagNames.split(',').take(2).toList(),
            label: l.tags,
            addLabel: l.addTag,
            removeLabel: l.removeTag,
            duplicateError: l.duplicateTag,
            onChanged: (v) => setState(() => tags = v),
          ),
          Row(
            children: [
              Expanded(child: caption(l.rating)),
              Flexible(
                flex: 3,
                child: AnxRating(
                  label: l.rating,
                  value: rating,
                  onChanged: (v) => setState(() => rating = v),
                ),
              ),
            ],
          ),
        ]),
        section(
          AnxGlyph.calendar,
          l.dayBreakdown,
          [
            AnxSegments(
              options: [
                (label: l.calendarView, child: Text(l.calendarView)),
                (label: l.heatmapView, child: Text(l.heatmapView)),
              ],
              selected: heatmap ? 1 : 0,
              onChanged: (v) => setState(() => heatmap = v == 1),
            ),
            if (heatmap)
              AnxHeatmap(
                value: date,
                firstDate: DateTime(today.year - 2),
                lastDate: today,
                intensity: intensity,
                dayLabel: dayLabel,
                onChanged: choose,
              )
            else
              AnxCalendar(
                value: date,
                firstDate: DateTime(today.year - 2),
                lastDate: today,
                weekdays: l.weekdays.split(','),
                previousLabel: l.previous,
                nextLabel: l.next,
                intensity: intensity,
                dayLabel: dayLabel,
                onChanged: choose,
              ),
            Container(height: 1, color: s.line),
            if (editing)
              AnxReorderList<int>(
                items: cards,
                label: (i) => labels[i],
                itemBuilder: (_, i) =>
                    Text(labels[i], style: type(15, color: s.text)),
                onChanged: (order) => setState(() => cards = order),
              )
            else
              for (final i in cards) metrics[i],
          ],
          action: AnxPress(
            label: editing ? l.confirm : l.editCards,
            onTap: () => setState(() => editing = !editing),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Text(
                editing ? l.confirm : l.editCards,
                style: type(14, color: s.accent, weight: 600),
              ),
            ),
          ),
        ),
        if (!s.ink)
          section(AnxGlyph.palette, l.themeSeed, [
            AnxColorPicker(
              value: seed,
              names: colorNames,
              hint: l.customColor,
              applyLabel: l.applyColor,
              errorLabel: l.hexHint,
              onChanged: (color) => setState(() => seed = color),
            ),
          ]),
        section(AnxGlyph.file, l.previewFiles, [
          AnxFileField(
            label: widget.pickFiles == null ? l.pickSamples : l.pickFiles,
            errorLabel: l.pickFailed,
            dropBuilder: widget.dropBuilder,
            onPick:
                widget.pickFiles ??
                () async => [
                  '${books[0]}.epub',
                  '${books[1]}.pdf',
                  '${books[2]}.txt',
                ],
            onChanged: (v) => setState(() {
              files = v;
              page = 0;
            }),
          ),
          caption(l.previewOnly),
          if (files.isNotEmpty) ...[
            SizedBox(
              height: 116,
              child: AnxCarousel(
                key: ObjectKey(files),
                count: files.length,
                index: page,
                label: l.previewFiles,
                fraction: .84,
                onChanged: (i) => setState(() => page = i),
                itemBuilder: (context, index) {
                  final name = files[index];
                  final ext = name.split('.').last.toLowerCase();
                  final supported =
                      name.contains('.') &&
                      (widget.extensions ??
                              const [
                                'epub',
                                'mobi',
                                'azw3',
                                'fb2',
                                'txt',
                                'pdf',
                              ])
                          .contains(ext);
                  return Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: s.tint(.08),
                      borderRadius: s.corners(16),
                      border: Border.all(color: s.line),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type(15, weight: 620, color: s.text),
                        ),
                        caption(
                          supported ? ext.toUpperCase() : l.unsupportedFile,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            AnxPagination(
              index: page,
              count: files.length,
              previousLabel: l.previousPage,
              nextLabel: l.nextPage,
              onChanged: (i) => setState(() => page = i),
            ),
          ],
          Row(
            children: [
              Expanded(child: caption(l.loadingDemo)),
              AnxSwitch(
                label: l.loadingDemo,
                compact: true,
                value: loading,
                onChanged: (v) => setState(() => loading = v),
              ),
            ],
          ),
          AnxProgress(label: l.loading, value: loading ? null : .64),
        ]),
        section(AnxGlyph.list, l.readingQueue, [
          caption(l.groupHint),
          SizedBox(
            height: 264,
            child: AnxSortableList<List<int>>(
              items: queue,
              label: queueLabel,
              itemBuilder: (_, entry) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  queueLabel(entry),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(15, color: s.text),
                ),
              ),
              onReorder: (from, to) =>
                  setState(() => queue.insert(to, queue.removeAt(from))),
              onGroup: (source, target) => setState(() {
                queue.remove(source);
                target.addAll(source);
              }),
            ),
          ),
        ]),
      ],
    );
  }
}
