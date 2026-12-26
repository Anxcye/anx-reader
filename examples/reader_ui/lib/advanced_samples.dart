import 'dart:async';

import 'package:flutter/material.dart' show Scaffold, TimeOfDay, DateTimeRange;
import 'package:flutter/widgets.dart';
import 'anx_ui.dart';
import 'cover.dart';
import 'l10n/generated/strings.dart';
import 'lab_scope.dart';
import 'widgets/theme.dart' show type, readableAccent;

/// All edits, including folder moves, live only for the duration of this route.
class AdvancedSamples extends StatefulWidget {
  const AdvancedSamples({
    super.key,
    this.ink = false,
    this.dark = false,
    this.motion = true,
    this.seed,
    this.radius,
  });
  final bool ink, dark, motion;
  final Color? seed;
  final double? radius;
  @override
  State<AdvancedSamples> createState() => _AdvancedSamplesState();
}

class _AdvancedSamplesState extends State<AdvancedSamples> {
  late Display mode = widget.ink ? Display.ink : Display.soft;
  late bool dark = widget.dark, motion = widget.motion;
  int tab = 0, revision = 0;
  final visited = {0};
  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return LabScope(
      child: AnxTheme(
        display: mode,
        dark: dark,
        motion: motion && !reduced,
        cornerRadius: widget.radius,
        accentColor: readableAccent(
          widget.seed ?? const Color(0xff146754),
          dark,
        ),
        child: Builder(
          builder: (context) {
            final l = Strings.of(context);
            final s = AnxTheme.of(context);
            return Scaffold(
              backgroundColor: s.canvas,
              body: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
                          child: Row(
                            children: [
                              if (Navigator.canPop(context))
                                _IconAction(
                                  l.back,
                                  AnxGlyph.back,
                                  () => Navigator.maybePop(context),
                                )
                              else
                                const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  l.advancedTitle,
                                  style: s.heading(21),
                                ),
                              ),
                              _IconAction(
                                l.reset,
                                AnxGlyph.refresh,
                                () => setState(() {
                                  revision++;
                                  visited
                                    ..clear()
                                    ..add(tab);
                                }),
                              ),
                              if (!s.ink)
                                _IconAction(
                                  dark ? l.light : l.dark,
                                  dark ? AnxGlyph.sun : AnxGlyph.moon,
                                  () => setState(() => dark = !dark),
                                ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          child: Row(
                            children: [
                              Expanded(
                                child: _Segments(
                                  ['Liquid', 'Soft', l.ink],
                                  mode.index,
                                  (i) =>
                                      setState(() => mode = Display.values[i]),
                                ),
                              ),
                              const SizedBox(width: 14),
                              AnxSwitch(
                                label: l.motion,
                                value: s.motion,
                                compact: MediaQuery.sizeOf(context).width < 355,
                                onChanged: s.ink || reduced
                                    ? null
                                    : (v) => setState(() => motion = v),
                              ),
                            ],
                          ),
                        ),
                        AnxTabs(
                          labels: [
                            l.feedbackTab,
                            l.actionTab,
                            l.pickerTab,
                            l.layoutTab,
                            l.shelfTab,
                          ],
                          selected: tab,
                          onChanged: (i) {
                            FocusManager.instance.primaryFocus?.unfocus();
                            setState(() {
                              visited.add(i);
                              tab = i;
                            });
                          },
                        ),
                        Expanded(
                          child: AnxToaster(
                            key: ValueKey(revision),
                            child: IndexedStack(
                              index: tab,
                              children: [
                                for (final (i, body) in const [
                                  _FeedbackDemo(),
                                  _ActionsDemo(),
                                  _PickerDemo(),
                                  _LayoutDemo(),
                                  _ShelfDemo(),
                                ].indexed)
                                  if (!visited.contains(i))
                                    const SizedBox.shrink()
                                  else
                                    TickerMode(
                                      enabled: i == tab,
                                      child: ExcludeFocus(
                                        excluding: i != tab,
                                        child: ListView(
                                          primary: false,
                                          padding: const EdgeInsets.fromLTRB(
                                            20,
                                            24,
                                            20,
                                            44,
                                          ),
                                          children: [body],
                                        ),
                                      ),
                                    ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction(this.label, this.icon, this.onTap);
  final String label;
  final AnxGlyph icon;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return AnxTooltip(
      message: label,
      child: AnxPress(
        label: label,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: AnxLineIcon(
              icon,
              size: 21,
              color: onTap == null ? s.secondary : s.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _Segments extends StatelessWidget {
  const _Segments(this.options, this.index, this.onChanged);
  final List<String> options;
  final int index;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => AnxSegments(
    options: [
      for (final label in options)
        (label: label, child: Text(label, style: type(13, weight: 600))),
    ],
    selected: index,
    onChanged: onChanged,
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title, {this.hint, this.trailing, required this.child});
  final String title;
  final String? hint;
  final Widget? trailing;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: s.heading(18, weight: 650))),
              ?trailing,
            ],
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(hint!, style: type(13, color: s.secondary)),
            ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _FeedbackDemo extends StatefulWidget {
  const _FeedbackDemo();
  @override
  State<_FeedbackDemo> createState() => _FeedbackDemoState();
}

class _FeedbackDemoState extends State<_FeedbackDemo> {
  int state = 0, unread = 3, percent = 64;
  bool visible = true, expanded = false;
  Timer? sync, retry;
  @override
  void dispose() {
    sync?.cancel();
    retry?.cancel();
    super.dispose();
  }

  void run() {
    sync?.cancel();
    setState(() {
      visible = true;
      percent = 0;
    });
    sync = Timer.periodic(const Duration(milliseconds: 370), (timer) {
      setState(() {
        percent += 10;
        if (percent == 100) {
          timer.cancel();
          unread++;
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          l.activityHeading,
          trailing: AnxCountBadge(
            count: unread,
            child: _IconAction(
              l.notifications,
              AnxGlyph.message,
              () => setState(() => unread = unread > 0 ? 0 : 3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (visible)
                AnxBanner(
                  title: percent == 100 ? l.syncReady : l.syncLabel,
                  glyph: percent == 100 ? AnxGlyph.check : AnxGlyph.cloud,
                  progress: percent / 100,
                  trailing: _IconAction(
                    l.close,
                    AnxGlyph.close,
                    () => setState(() => visible = false),
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: AnxButton(
                      label: visible ? l.startSync : l.showNotice,
                      glyph: visible ? AnxGlyph.refresh : AnxGlyph.message,
                      style: AnxButtonStyle.secondary,
                      onTap: visible
                          ? run
                          : () => setState(() => visible = true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AnxButton(
                      label: l.badgeTitle,
                      glyph: AnxGlyph.add,
                      onTap: () => setState(() => unread++),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              AnxDisclosure(
                label: l.disclosureTitle,
                expanded: expanded,
                onChanged: (v) => setState(() => expanded = v),
                child: Text(l.syncDetail, style: type(14, color: s.secondary)),
              ),
            ],
          ),
        ),
        _Section(
          l.dataState,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Segments([l.emptyLabel, l.loading, l.errorLabel], state, (i) {
                retry?.cancel();
                setState(() => state = i);
              }),
              const SizedBox(height: 14),
              AnxPanel(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 156),
                  child: Center(
                    child: AnxSwap(
                      value: state,
                      child: switch (state) {
                        0 => AnxStatusView(
                          title: l.emptyShelf,
                          glyph: AnxGlyph.shelf,
                          detail: l.emptyDetail,
                        ),
                        1 => AnxSkeleton(
                          label: l.loading,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final fraction in [.72, .54])
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    children: [
                                      const AnxPlaceholder(
                                        width: 46,
                                        height: 64,
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            FractionallySizedBox(
                                              widthFactor: fraction,
                                              child: const AnxPlaceholder(
                                                height: 15,
                                              ),
                                            ),
                                            const SizedBox(height: 10),
                                            const AnxPlaceholder(
                                              width: 80,
                                              height: 9,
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
                        _ => AnxStatusView(
                          title: l.errorTitle,
                          glyph: AnxGlyph.alert,
                          detail: l.errorDetail,
                          action: AnxButton(
                            label: l.retryLabel,
                            glyph: AnxGlyph.refresh,
                            onTap: () {
                              setState(() => state = 1);
                              retry?.cancel();
                              retry = Timer(
                                const Duration(milliseconds: 1400),
                                () => setState(() => state = 0),
                              );
                            },
                          ),
                        ),
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PickerDemo extends StatefulWidget {
  const _PickerDemo();
  @override
  State<_PickerDemo> createState() => _PickerDemoState();
}

class _PickerDemoState extends State<_PickerDemo> {
  Set<int> tags = {0, 3};
  TimeOfDay time = const TimeOfDay(hour: 21, minute: 30);
  final now = DateTime.now();
  late DateTimeRange range = DateTimeRange(
    start: DateTime(now.year, now.month, 8),
    end: DateTime(now.year, now.month, 15),
  );
  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          l.pickLabels,
          child: AnxMultiSelect<int>(
            options: l.topicNames.split(',').asMap(),
            selected: tags,
            label: l.pickLabels,
            searchHint: l.search,
            noResults: l.noResults,
            clearLabel: l.clear,
            closeLabel: l.confirm,
            onChanged: (v) => setState(() => tags = v),
          ),
        ),
        _Section(
          l.timeLabel,
          child: AnxTimePicker(
            value: time,
            onChanged: (v) => setState(() => time = v),
            hourLabel: l.hoursLabel,
            minuteLabel: l.minutesLabel,
            decrease: l.decrease,
            increase: l.increase,
          ),
        ),
        _Section(
          l.dateRangeLabel,
          child: AnxPanel(
            child: AnxDateRangePicker(
              value: range,
              firstDate: DateTime(now.year - 2),
              lastDate: DateTime(now.year + 2, 12, 31),
              weekdays: l.weekdays.split(','),
              previousLabel: l.previous,
              nextLabel: l.next,
              endHint: l.chooseEnd,
              onChanged: (v) => setState(() => range = v),
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionsDemo extends StatefulWidget {
  const _ActionsDemo();
  @override
  State<_ActionsDemo> createState() => _ActionsDemoState();
}

class _ActionsDemoState extends State<_ActionsDemo> {
  final books = [0, 1, 2];
  final saved = <int>{};
  final folders = <int, String>{};
  int size = 18;
  String note = '';
  void showTools(bool assistant) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    String question = '', answerFor = '';
    showAnxSheet<void>(
      context,
      closeLabel: l.close,
      expandLabel: l.expandSheet,
      collapseLabel: l.collapseSheet,
      headerBuilder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 10, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                assistant ? l.assistant : l.readerTools,
                style: s.heading(20),
              ),
            ),
            _IconAction(l.close, AnxGlyph.close, () => Navigator.pop(context)),
          ],
        ),
      ),
      sliverBuilder: (context) => StatefulBuilder(
        builder: (context, refresh) {
          void send() {
            if (question.trim().isEmpty) return;
            FocusScope.of(context).unfocus();
            refresh(() => answerFor = question.trim());
          }

          return SliverList.list(
            children: [
              Text(
                l.sampleSentence,
                style: type(
                  size.toDouble(),
                  color: s.text,
                ).copyWith(height: 1.72),
              ),
              const SizedBox(height: 22),
              if (assistant) ...[
                Text(l.localHint, style: type(13, color: s.secondary)),
                const SizedBox(height: 16),
                AnxTextFormField(
                  label: l.askSample,
                  hint: l.askHint,
                  onChanged: (text) => refresh(() => question = text),
                  onSubmitted: (_) => send(),
                  suffix: _IconAction(
                    l.sendLabel,
                    AnxGlyph.send,
                    question.trim().isEmpty ? null : send,
                  ),
                ),
                if (answerFor.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: AnxBanner(
                      title: answerFor,
                      glyph: AnxGlyph.spark,
                      detail: l.localAnswer,
                    ),
                  ),
              ] else ...[
                AnxSlider(
                  label: l.fontSize,
                  value: size - 14,
                  divisions: 14,
                  format: (n) => '${14 + n}',
                  onChanged: (n) {
                    setState(() => size = 14 + n);
                    refresh(() {});
                  },
                ),
                const SizedBox(height: 18),
                AnxTextFormField(
                  label: l.note,
                  maxLines: 3,
                  initialValue: note,
                  onChanged: (text) => note = text,
                ),
                const SizedBox(height: 16),
                AnxButton(
                  label: l.confirm,
                  glyph: AnxGlyph.check,
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget book(int id) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    final title = bookTitle(l, id);
    final save = AnxMenuItem(
      saved.contains(id) ? l.removeSaved : l.saveBook,
      AnxGlyph.heart,
      () => setState(() {
        if (!saved.add(id)) saved.remove(id);
      }),
    );
    final remove = AnxMenuItem(l.removeItem, AnxGlyph.trash, () {
      final index = books.indexOf(id);
      setState(() => books.remove(id));
      AnxToaster.of(context).show(
        '$title · ${l.removeItem}',
        icon: AnxGlyph.trash,
        undo: () {
          if (mounted && !books.contains(id)) {
            setState(() => books.insert(index.clamp(0, books.length), id));
          }
        },
      );
    });
    return AnxSwipeActions(
      key: ValueKey('swipe-$id'),
      actions: [save, remove],
      showLabel: l.showTools,
      hideLabel: l.hideTools,
      child: AnxContextMenu(
        label: title,
        closeLabel: l.close,
        items: [
          save,
          AnxMenuItem.submenu(l.moveLabel, AnxGlyph.folders, [
            for (final folder in l.sampleFolders.split(','))
              AnxMenuItem(folder, AnxGlyph.folders, () {
                setState(() => folders[id] = folder);
                AnxToaster.of(
                  context,
                ).show('${l.movedLabel} · $folder', icon: AnxGlyph.folders);
              }),
          ]),
          remove,
        ],
        anchorBuilder: (context, open) => AnxPress(
          label: '$title · ${l.menuHeading}',
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                SizedBox(width: 46, child: BookJacket(id)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type(16, color: s.text, weight: 650),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        folders[id] ?? bookAuthor(l, id),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type(13, color: s.secondary),
                      ),
                    ],
                  ),
                ),
                if (saved.contains(id))
                  AnxLineIcon(AnxGlyph.heart, color: s.accent, size: 18),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: AnxLineIcon(
                    AnxGlyph.more,
                    color: s.secondary,
                    size: 21,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    return Column(
      children: [
        _Section(
          l.menuHeading,
          hint: l.menuHelp,
          child: Column(
            children: [
              if (books.isEmpty)
                AnxButton(
                  label: l.reset,
                  onTap: () => setState(() => books.addAll([0, 1, 2])),
                ),
              for (final id in books) book(id),
            ],
          ),
        ),
        _Section(
          l.readingSample,
          child: AnxPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.chapter, style: type(13, weight: 600, color: s.accent)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    l.sampleSentence,
                    style: type(
                      size.toDouble(),
                      color: s.text,
                    ).copyWith(height: 1.7),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: AnxButton(
                        label: l.readerTools,
                        glyph: AnxGlyph.type,
                        style: AnxButtonStyle.secondary,
                        onTap: () => showTools(false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AnxButton(
                        label: l.assistant,
                        glyph: AnxGlyph.spark,
                        onTap: () => showTools(true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _LayoutDemo extends StatefulWidget {
  const _LayoutDemo();
  @override
  State<_LayoutDemo> createState() => _LayoutDemoState();
}

class _LayoutDemoState extends State<_LayoutDemo> {
  double fraction = .37;
  List<int> cards = [0, 1, 2];
  final wide = {0};
  int chapter = 0;
  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    final chapters = l.chapterNames.split(',');
    final labels = [l.timeToday, l.readingDays, l.sessions, l.totalBooks];
    final values = ['46 ${l.minute}', '18 ${l.daysUnit}', '32', '7'];
    final available = [
      for (final i in labels.asMap().keys)
        if (!cards.contains(i)) i,
    ];
    return Column(
      children: [
        _Section(
          l.splitLabel,
          hint: l.splitHelp,
          child: SizedBox(
            height: 186,
            child: AnxSplitView(
              fraction: fraction,
              onChanged: (v) => setState(() => fraction = v),
              label: l.splitLabel,
              minimum: 80,
              leading: ListView.builder(
                primary: false,
                itemCount: chapters.length,
                itemBuilder: (_, i) => AnxPress(
                  label: chapters[i],
                  selected: chapter == i,
                  onTap: () => setState(() => chapter = i),
                  child: Container(
                    alignment: AlignmentDirectional.centerStart,
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    decoration: BoxDecoration(
                      color: chapter == i ? s.tint(.11) : null,
                      borderRadius: s.corners(12),
                      border: chapter == i && s.ink
                          ? Border.all(color: s.text)
                          : null,
                    ),
                    child: Text(
                      chapters[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(
                        14,
                        color: chapter == i ? s.accent : s.secondary,
                        weight: chapter == i ? 700 : 500,
                      ),
                    ),
                  ),
                ),
              ),
              trailing: ListView(
                primary: false,
                children: [
                  Text(chapters[chapter], style: s.heading(19)),
                  const SizedBox(height: 12),
                  Text(
                    l.sampleSentence,
                    style: type(15, color: s.text).copyWith(height: 1.85),
                  ),
                ],
              ),
            ),
          ),
        ),
        _Section(
          l.editCards,
          hint: l.cardHelp,
          trailing: available.isEmpty
              ? null
              : AnxContextMenu(
                  label: l.addCard,
                  closeLabel: l.close,
                  items: [
                    for (final i in available)
                      AnxMenuItem(
                        labels[i],
                        AnxGlyph.add,
                        () => setState(() => cards.add(i)),
                      ),
                  ],
                  longPress: false,
                  anchorBuilder: (_, open) =>
                      _IconAction(l.addCard, AnxGlyph.add, open),
                ),
          child: cards.isEmpty
              ? AnxStatusView(title: l.addCard, glyph: AnxGlyph.chart)
              : AnxReorderGrid<int>(
                  items: cards,
                  fullWidth: wide.contains,
                  onChanged: (items) => setState(() => cards = items),
                  itemBuilder: (context, i) => Container(
                    padding: const EdgeInsets.fromLTRB(12, 12, 8, 6),
                    decoration: BoxDecoration(
                      color: wide.contains(i) ? s.tint(.09) : s.panel,
                      borderRadius: s.corners(20),
                      border: Border.all(color: s.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          labels[i],
                          style: type(13, color: s.secondary, weight: 550),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: FittedBox(
                                alignment: AlignmentDirectional.centerStart,
                                fit: BoxFit.scaleDown,
                                child: Text(values[i], style: s.heading(25)),
                              ),
                            ),
                            if (wide.contains(i))
                              AnxRing(
                                value: .76,
                                label: labels[i],
                                size: 34,
                                child: AnxLineIcon(
                                  AnxGlyph.chart,
                                  size: 16,
                                  color: s.accent,
                                ),
                              ),
                          ],
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            _IconAction(
                              l.resizeCard,
                              AnxGlyph.width,
                              () => setState(() {
                                if (!wide.add(i)) wide.remove(i);
                              }),
                            ),
                            _IconAction(
                              l.removeItem,
                              AnxGlyph.remove,
                              () => setState(() => cards.remove(i)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _ShelfDemo extends StatefulWidget {
  const _ShelfDemo();
  @override
  State<_ShelfDemo> createState() => _ShelfDemoState();
}

class _ShelfDemoState extends State<_ShelfDemo> {
  int folder = 0;
  final groups = [
    [0, 1, 2, 3, 4, 5],
    [6, 7],
    [8],
  ];
  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    final names = l.sampleFolders.split(',');
    final books = groups[folder];
    void move(int id, int target) {
      final from = folder;
      final index = books.indexOf(id);
      if (target == from || index < 0) return;
      setState(() {
        books.remove(id);
        groups[target].add(id);
      });
      AnxToaster.of(context).show(
        '${bookTitle(l, id)} · ${names[target]}',
        icon: AnxGlyph.folders,
        undo: () {
          if (!mounted || !groups[target].contains(id)) return;
          setState(() {
            groups[target].remove(id);
            books.insert(index.clamp(0, books.length), id);
          });
        },
      );
    }

    void step(int id, int delta) => setState(() {
      final index = books.indexOf(id);
      books.removeAt(index);
      books.insert(index + delta, id);
    });
    return _Section(
      l.library,
      hint: l.shelfHelp,
      child: Column(
        children: [
          Row(
            children: [
              for (final (i, name) in names.indexed)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: AnxDropZone<int>(
                      accept: (id) => i != folder && books.contains(id),
                      onDrop: (id) => move(id, i),
                      child: AnxPress(
                        label: '$name · ${groups[i].length}',
                        selected: i == folder,
                        onTap: () => setState(() => folder = i),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: folder == i ? s.accent : s.panel,
                            borderRadius: s.corners(14),
                            border: Border.all(
                              color: folder == i ? s.accent : s.line,
                            ),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              children: [
                                AnxLineIcon(
                                  AnxGlyph.folders,
                                  color: folder == i ? s.onAccent : s.secondary,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '$name  ${groups[i].length}',
                                  style: type(
                                    14,
                                    weight: 600,
                                    color: folder == i ? s.onAccent : s.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          if (books.isEmpty)
            AnxStatusView(title: l.emptyShelf, glyph: AnxGlyph.folders),
          AnxReorderGrid<int>(
            items: books,
            columns: MediaQuery.sizeOf(context).width >= 580 ? 5 : 3,
            // Leave the folder under the pointer visible throughout a drag.
            dragAnchorStrategy: (_, _, _) => const Offset(31, -30),
            feedbackBuilder: (_, id) =>
                SizedBox(width: 62, child: BookJacket(id)),
            spacing: 18,
            onChanged: (items) => setState(() => groups[folder] = items),
            itemBuilder: (_, id) => AnxContextMenu(
              label: bookTitle(l, id),
              closeLabel: l.close,
              longPress: false,
              items: [
                if (id != books.first)
                  AnxMenuItem(l.moveEarlier, AnxGlyph.left, () => step(id, -1)),
                if (id != books.last)
                  AnxMenuItem(l.moveLater, AnxGlyph.right, () => step(id, 1)),
                AnxMenuItem.submenu(l.moveLabel, AnxGlyph.folders, [
                  for (final (i, name) in names.indexed)
                    if (i != folder)
                      AnxMenuItem(name, AnxGlyph.folders, () => move(id, i)),
                ]),
              ],
              anchorBuilder: (_, open) => AnxPress(
                label: bookTitle(l, id),
                onTap: open,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BookJacket(id),
                    const SizedBox(height: 9),
                    Text(
                      bookTitle(l, id),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(13, weight: 600, color: s.text),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
