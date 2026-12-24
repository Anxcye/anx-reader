import 'package:flutter/material.dart' show Scaffold, Theme;
import 'package:flutter/widgets.dart';

import 'anx_ui.dart';
import 'lab_scope.dart';
import 'l10n/generated/strings.dart';
import 'pages/design.dart';
import 'pages/settings.dart';
import 'pages/shelf.dart';
import 'pages/statistics.dart';
import 'widgets/theme.dart' show type, readableAccent, AnxTween;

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
    with SingleTickerProviderStateMixin {
  late final PreviewData data;
  bool initialized = false;
  late ReaderPage page = widget.initialPage;
  int? book;
  bool design = false;
  bool get modal => design || book != null;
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
    if (initialized) return;
    data = PreviewData(
      widget.seedColor,
      ink: widget.ink,
      dark: Theme.of(context).brightness == Brightness.dark,
    );
    initialized = true;
  }

  @override
  void dispose() {
    _entrance?.dispose();
    data.dispose();
    super.dispose();
  }

  void dismiss() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      design = false;
      book = null;
    });
  }

  void select(ReaderPage next) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (page == next) return;
    if (data.motion && !data.ink && !MediaQuery.disableAnimationsOf(context)) {
      entrance.forward(from: 0);
    } else {
      _entrance?.value = 1;
    }
    setState(() => page = next);
  }

  void details(int id) => setState(() => book = id);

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
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final margin = data.margin;
    final title = [l.library, l.statistics, l.preferences][page.index];
    final nav = _Destinations(current: page, wide: wide, onSelect: select);
    final header = Padding(
      padding: EdgeInsets.fromLTRB(margin, 10, margin - 8, 12),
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
                  style: type(29, color: s.text, weight: 760, spacing: -.65),
                ),
              ),
            ),
          ),
          PageAction(
            s.dark ? AnxGlyph.sun : AnxGlyph.moon,
            s.dark ? l.light : l.dark,
            () => data.change(() {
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
            () => setState(() => design = true),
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
            showStats: () => select(ReaderPage.statistics),
          ),
          StatisticsPage(openBook: details),
          SettingsPage(editStyle: () => setState(() => design = true)),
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
              if (modal) ...[
                ModalBarrier(
                  color: s.ink
                      ? const Color(0x26000000)
                      : const Color(0x520f1820),
                  dismissible: true,
                  onDismiss: dismiss,
                  semanticsLabel: l.close,
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: AnxSnapSheet(
                        initialHeight: design ? .78 : .58,
                        expandLabel: l.expandSheet,
                        collapseLabel: l.collapseSheet,
                        onDismiss: dismiss,
                        header: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 10, 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  design ? l.pageDesign : l.bookInfo,
                                  style: type(20, weight: 700, color: s.text),
                                ),
                              ),
                              PageAction(AnxGlyph.close, l.close, dismiss),
                            ],
                          ),
                        ),
                        children: design
                            ? [
                                const AppearanceEditor(),
                                const SizedBox(height: 16),
                                AnxButton(label: l.confirm, onTap: dismiss),
                              ]
                            : [BookDetails(index: book!, close: dismiss)],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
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
    final items = [
      for (final page in ReaderPage.values)
        Builder(
          builder: (context) {
            final glyph = [
              AnxGlyph.shelf,
              AnxGlyph.bars,
              AnxGlyph.settings,
            ][page.index];
            final label = [l.library, l.navStats, l.preferences][page.index];
            final active = page == current;
            final color = active ? s.onAccent : s.secondary;
            return AnxPress(
              label: label,
              selected: active,
              onTap: () => onSelect(page),
              radius: 24,
              key: ValueKey('tab-${page.name}'),
              child: AnxTween(
                active ? 1 : 0,
                (t) => Container(
                  alignment: Alignment.center,
                  height: wide ? 78 : 50,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: s.accent.withValues(alpha: t),
                    borderRadius: s.corners(24, scale: .78),
                  ),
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
                          strokeWidth: active ? 2 : 1.75,
                        ),
                        SizedBox(width: wide ? 0 : 7, height: wide ? 6 : 0),
                        Text(
                          label,
                          style: type(
                            14,
                            weight: active ? 680 : 520,
                            color: color,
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
    ];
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
      child: wide
          ? Column(mainAxisSize: MainAxisSize.min, children: items)
          : Row(children: [for (final item in items) Expanded(child: item)]),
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
