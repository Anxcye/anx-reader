import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

/// Tab touches and page swipes share a selection. Jump directly for ink or
/// reduced motion while still allowing the user to drag the page.
class ReaderTabView extends StatefulWidget {
  const ReaderTabView({
    super.key,
    required this.labels,
    required this.children,
    this.initialIndex = 0,
    this.preloadPages = false,
  })  : assert(labels.length == children.length),
        assert(initialIndex >= 0 && initialIndex < labels.length);
  final List<String> labels;
  final List<Widget> children;
  final int initialIndex;
  final bool preloadPages;
  @override
  State<ReaderTabView> createState() => _ReaderTabViewState();
}

class _ReaderTabViewState extends State<ReaderTabView> {
  late final pages = PageController(initialPage: widget.initialIndex);
  late int selected = widget.initialIndex;
  int? destination;
  bool _preloaded = false;
  Animation<double>? _opening;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.preloadPages || _preloaded) return;
    _opening?.removeStatusListener(_onTransition);
    _opening = ModalRoute.of(context)?.animation;
    if (_opening == null || _opening!.isCompleted) {
      _preloaded = true;
    } else {
      _opening!.addStatusListener(_onTransition);
    }
  }

  void _onTransition(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _opening?.removeStatusListener(_onTransition);
    setState(() => _preloaded = true);
  }

  @override
  void dispose() {
    _opening?.removeStatusListener(_onTransition);
    pages.dispose();
    super.dispose();
  }

  Future<void> select(int index, bool motion) async {
    if (!pages.hasClients) return;
    setState(() {
      selected = index;
      destination = index;
    });
    if (motion) {
      await pages.animateToPage(index,
          duration: const Duration(milliseconds: 230),
          curve: Curves.easeOutCubic);
    } else {
      pages.jumpToPage(index);
    }
    if (mounted && destination == index) {
      destination = null;
      setState(() => selected = pages.page?.round() ?? index);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ReaderComponentTheme.ensure(context, Builder(builder: (context) {
        final motion = ui.AnxTheme.of(context).motion;
        final cache =
            widget.preloadPages && _preloaded && widget.children.length > 1;
        return Column(children: [
          ui.AnxTabs(
              labels: widget.labels,
              selected: selected,
              onChanged: (i) => select(i, motion)),
          Expanded(
              child: PageView(
            controller: pages,
            // Let the dialog open with just its initial page. Once settled,
            // retain the small set of forms across swipes, including drafts.
            allowImplicitScrolling: cache,
            scrollCacheExtent: cache
                ? ScrollCacheExtent.viewport(widget.children.length - 1.0)
                : null,
            onPageChanged: (i) {
              if (destination == null) setState(() => selected = i);
            },
            children: widget.children,
          )),
        ]);
      }));
}
