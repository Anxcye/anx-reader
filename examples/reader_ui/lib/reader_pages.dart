import 'package:flutter/material.dart' show Scaffold, Theme;
import 'package:flutter/widgets.dart';

import 'anx_ui.dart';
import 'cover.dart';
import 'lab_scope.dart';
import 'l10n/generated/strings.dart';
import 'pages/design.dart';
import 'pages/settings.dart';
import 'pages/shelf.dart';
import 'pages/statistics.dart';
import 'widgets/theme.dart' show type, readableAccent, AnxTween, AnxMotion;

export 'pages/design.dart' show ReaderPage;

/// A single, disposable design session shared by the three destinations.
class ReaderPagesPreview extends StatefulWidget {
  const ReaderPagesPreview({
    super.key,
    this.initialPage = ReaderPage.shelf,
    this.seedColor = const Color(0xff147560),
    this.ink = false,
  });
  final Color seedColor;
  final ReaderPage initialPage;
  final bool ink;
  @override
  State<ReaderPagesPreview> createState() => _ReaderPagesPreviewState();
}

class _ReaderPagesPreviewState extends State<ReaderPagesPreview>
    with TickerProviderStateMixin {
  late final PreviewData data;
  bool initialized = false;
  late ReaderPage page = widget.initialPage;
  int? book;
  PreviewSheet? sheet;
  bool get modal => sheet != null;
  AnimationController? _sheetMotion;
  AnimationController get sheetMotion => _sheetMotion ??= AnimationController(
    vsync: this,
    duration: AnxMotion.enter,
    reverseDuration: AnxMotion.exit,
  );
  final toaster = GlobalKey<AnxToasterState>();
  bool get animated =>
      data.motion && !data.ink && !MediaQuery.disableAnimationsOf(context);
  AnimationController? _entrance;
  AnimationController get entrance => _entrance ??= AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 175),
  );
  late final Animation<Offset> slide = Tween<Offset>(
    begin: const Offset(0, .018),
    end: Offset.zero,
  ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(entrance);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    if (initialized) {
      if (data.followSystem) data.dark = dark;
      return;
    }
    data = PreviewData(
      widget.seedColor,
      ink: widget.ink,
      dark: Theme.of(context).brightness == Brightness.dark,
    );
    data.followSystem = dark == data.dark;
    initialized = true;
  }

  @override
  void dispose() {
    _sheetMotion?.dispose();
    _entrance?.dispose();
    data.dispose();
    super.dispose();
  }

  void show(PreviewSheet target) {
    FocusManager.instance.primaryFocus?.unfocus();
    toaster.currentState?.clear();
    if (animated) {
      sheetMotion.forward(from: 0);
    } else {
      sheetMotion.value = 1;
    }
    setState(() => sheet = target);
  }

  void clearSheet() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      sheet = null;
      book = null;
    });
  }

  void dismiss() {
    if (!animated) return clearSheet();
    if (sheetMotion.status == AnimationStatus.reverse) return;
    sheetMotion.reverse().then((_) {
      if (mounted && modal) clearSheet();
    });
  }

  void select(ReaderPage next) {
    if (page == next) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (animated) {
      entrance.forward(from: 0);
    } else {
      _entrance?.value = 1;
    }
    toaster.currentState?.clear();
    setState(() => page = next);
  }

  void details(int id) {
    book = id;
    show(PreviewSheet.book);
  }

  @override
  Widget build(BuildContext context) => LabScope(
    child: PageScope(
      data: data,
      child: ListenableBuilder(
        listenable: data,
        builder: (context, _) => AnxTheme(
          display: data.ink ? Display.ink : Display.soft,
          dark: data.dark,
          motion: data.motion && !MediaQuery.disableAnimationsOf(context),
          accentColor: readableAccent(data.seed, data.dark),
          cornerRadius: data.radius.toDouble(),
          child: Builder(builder: frame),
        ),
      ),
    ),
  );

  Widget frame(BuildContext context) {
    final s = AnxTheme.of(context);
    final l = Strings.of(context);
    final wide = MediaQuery.sizeOf(context).width > 600;
    final margin = data.margin;
    final title = [l.library, l.navStats, l.preferences][page.index];
    final nav = _Destinations(current: page, wide: wide, onSelect: select);
    final header = Padding(
      padding: EdgeInsets.fromLTRB(margin, 2, margin - 8, 2),
      child: Row(
        children: [
          if (Navigator.canPop(context)) ...[
            PageAction(
              AnxGlyph.back,
              l.back,
              () => Navigator.maybePop(context),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  style: type(17, color: s.text, weight: 720, spacing: -.25),
                ),
              ),
            ),
          ),
          PageAction(
            s.dark ? AnxGlyph.sun : AnxGlyph.moon,
            s.dark ? l.light : l.dark,
            () => data.change(() {
              data.followSystem = false;
              if (data.ink) {
                data.ink = false;
                data.dark = true;
              } else {
                data.dark = !data.dark;
              }
            }),
          ),
          PageAction(
            AnxGlyph.palette,
            l.pageDesign,
            () => show(PreviewSheet.design),
          ),
        ],
      ),
    );
    final body = SlideTransition(
      position: s.motion ? slide : const AlwaysStoppedAnimation(Offset.zero),
      child: IndexedStack(
        index: page.index,
        children: [
          ShelfPage(
            openBook: details,
            show: show,
            active: page == ReaderPage.shelf && !modal,
          ),
          StatisticsPage(openBook: details),
          SettingsPage(show: show),
        ],
      ),
    );
    return PopScope(
      canPop: !modal,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && modal) dismiss();
      },
      child: Scaffold(
        backgroundColor: s.canvas,
        body: SafeArea(
          child: Stack(
            children: [
              ExcludeFocus(
                excluding: modal,
                child: ExcludeSemantics(
                  excluding: modal,
                  child: AnxToaster(
                    key: toaster,
                    bottom: wide ? 18 : 90,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1190),
                        child: Row(
                          children: [
                            if (wide) nav,
                            Expanded(
                              child: Column(
                                children: [
                                  header,
                                  Expanded(child: body),
                                  if (!wide &&
                                      MediaQuery.viewInsetsOf(context).bottom ==
                                          0)
                                    nav,
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (modal)
                AnxSheetLayer(
                  animation: s.motion
                      ? sheetMotion
                      : const AlwaysStoppedAnimation(1.0),
                  dismissLabel: l.close,
                  onDismiss: dismiss,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: _sheet(context, sheet!),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sheet(BuildContext context, PreviewSheet kind) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    final (title, height, content) = switch (kind) {
      PreviewSheet.book => (
        l.bookInfo,
        .58,
        BookDetails(
          index: book!,
          close: dismiss,
          onSaved: (i, old, previous) {
            toaster.currentState!.show(
              '${l.progressSaved} · ${data.readings[i]}%',
              undo: () => data.change(() {
                data.readings[i] = old;
                data.readOrder
                  ..remove(i)
                  ..insert(previous, i);
              }),
            );
          },
        ),
      ),
      PreviewSheet.design => (l.pageDesign, .78, const AppearanceEditor()),
      PreviewSheet.more => (l.moreSettings, .78, const MorePreferences()),
      PreviewSheet.about => (
        l.previewAbout,
        .36,
        Text(l.tryDesign, style: type(16, color: s.secondary)),
      ),
      PreviewSheet.sort => (l.sort, .57, const ShelfSorting()),
      PreviewSheet.tags => (l.filterTags, .52, const TagFilters()),
      PreviewSheet.importBook => (
        l.importPreview,
        .48,
        SampleImport(
          onSelect: (i) {
            data.change(() {
              data.library.insert(0, i);
              data.readOrder.add(i);
            });
            dismiss();
            toaster.currentState!.show(
              '${l.imported} · ${bookTitle(l, i)}',
              undo: () => data.change(() {
                data.library.remove(i);
                data.readOrder.remove(i);
              }),
            );
          },
        ),
      ),
    };
    return AnxSnapSheet(
      initialHeight: height,
      expandLabel: l.expandSheet,
      collapseLabel: l.collapseSheet,
      onDismiss: clearSheet,
      header: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 10, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(title, style: type(20, weight: 700, color: s.text)),
            ),
            PageAction(AnxGlyph.close, l.close, dismiss),
          ],
        ),
      ),
      children: [
        content,
        if (kind != PreviewSheet.book && kind != PreviewSheet.importBook) ...[
          const SizedBox(height: 16),
          AnxButton(label: l.confirm, onTap: dismiss),
        ],
      ],
    );
  }
}

class _Destinations extends StatelessWidget {
  const _Destinations({
    required this.current,
    required this.wide,
    required this.onSelect,
  });
  final ReaderPage current;
  final bool wide;
  final ValueChanged<ReaderPage> onSelect;

  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    Widget destination(ReaderPage page, double position) {
      final glyph = [
        AnxGlyph.shelf,
        AnxGlyph.bars,
        AnxGlyph.settings,
      ][page.index];
      final label = [l.library, l.navStats, l.preferences][page.index];
      final active = page == current;
      final strength = (1 - (position - page.index).abs()).clamp(0.0, 1.0);
      final color = Color.lerp(s.secondary, s.onAccent, strength)!;
      return AnxPress(
        label: label,
        selected: active,
        onTap: () => onSelect(page),
        radius: 24,
        key: ValueKey('tab-${page.name}'),
        child: Container(
          alignment: Alignment.center,
          height: wide ? 78 : 50,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Flex(
              direction: wide ? Axis.vertical : Axis.horizontal,
              mainAxisSize: MainAxisSize.min,
              children: [
                AnxLineIcon(
                  glyph,
                  size: 22,
                  color: color,
                  strokeWidth: 1.75 + .3 * strength,
                ),
                SizedBox(width: wide ? 0 : 7, height: wide ? 6 : 0),
                Text(
                  label,
                  style: type(
                    14,
                    weight: (520 + 160 * strength).round(),
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final bar = Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: s.panel,
        border: Border.all(color: s.line),
        borderRadius: s.corners(32),
        boxShadow: s.ink
            ? null
            : [
                BoxShadow(
                  color: s.text.withValues(alpha: .055),
                  offset: const Offset(0, 5),
                  blurRadius: 20,
                ),
              ],
      ),
      child: AnxTween(current.index.toDouble(), (t) {
        final items = [
          for (final page in ReaderPage.values) destination(page, t),
        ];
        final fraction = 1 / items.length;
        final align = 2 * t / (items.length - 1) - 1;
        return Stack(
          children: [
            Positioned.fill(
              child: FractionallySizedBox(
                alignment: AlignmentDirectional(
                  wide ? 0 : align,
                  wide ? align : 0,
                ),
                widthFactor: wide ? 1 : fraction,
                heightFactor: wide ? fraction : 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: s.accent,
                    borderRadius: s.corners(24, scale: .78),
                  ),
                ),
              ),
            ),
            if (wide)
              Column(mainAxisSize: MainAxisSize.min, children: items)
            else
              Row(children: [for (final item in items) Expanded(child: item)]),
          ],
        );
      }, ms: 385),
    );
    if (wide) {
      return SizedBox(
        width: 123,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: bar,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: bar,
      ),
    );
  }
}
