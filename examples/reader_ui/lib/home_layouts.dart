import 'dart:math' as math;
import 'package:flutter/widgets.dart';

/// Presentation-only layouts lifted from the home pages. The app owns its
/// controllers, interactions and providers. The lab supplies local fixtures.
class BookshelfFilterBar extends StatelessWidget {
  const BookshelfFilterBar({
    required this.filters,
    required this.tags,
    this.height = 40,
    super.key,
  });
  final List<Widget> filters;
  final Widget tags;
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 5),
      child: Row(
        children: [
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: filters),
            ),
          ),
          tags,
        ],
      ),
    ),
  );
}

class BookshelfGrid extends StatelessWidget {
  const BookshelfGrid({
    required this.coverWidth,
    required this.children,
    this.gridKey,
    this.hint,
    this.leading,
    this.controller,
    this.margin = 20,
    this.spacing = 20,
    this.rowSpacing = 30,
    this.coverAspectRatio,
    this.captionHeight = 56,
    super.key,
  });

  final double coverWidth, margin, spacing, rowSpacing, captionHeight;
  final double? coverAspectRatio;
  final Key? gridKey;
  final ScrollController? controller;
  final Widget? hint, leading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = math.max(1, constraints.maxWidth ~/ coverWidth);
      final available =
          constraints.maxWidth - margin * 2 - spacing * (columns - 1);
      final itemWidth = math.max(1.0, available / columns);
      final delegate = SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisExtent: coverAspectRatio == null
            ? null
            : itemWidth / coverAspectRatio! + captionHeight,
        childAspectRatio: 1 / 2.1,
        mainAxisSpacing: rowSpacing,
        crossAxisSpacing: spacing,
      );
      if (leading != null) {
        return CustomScrollView(
          controller: controller,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(margin, 10, margin, 24),
              sliver: SliverToBoxAdapter(child: leading),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(margin, 0, margin, 80),
              sliver: SliverGrid(
                gridDelegate: delegate,
                delegate: SliverChildListDelegate(children),
              ),
            ),
          ],
        );
      }
      return Column(
        children: [
          if (hint != null) hint!,
          Expanded(
            child: GridView(
              key: gridKey,
              controller: controller,
              padding: EdgeInsets.fromLTRB(margin, 12, margin, 80),
              gridDelegate: delegate,
              children: children,
            ),
          ),
        ],
      );
    },
  );
}

class StatisticsBody extends StatelessWidget {
  const StatisticsBody({
    required this.title,
    required this.dashboard,
    required this.chart,
    required this.dateBooks,
    this.controller,
    this.margin = 8,
    super.key,
  });

  final Widget title, dashboard, chart, dateBooks;
  final ScrollController? controller;
  final double margin;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: margin),
      child: Column(
        children: [
          title,
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth > 600) {
                  return Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [dashboard, chart],
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: ListView(
                          controller: controller,
                          children: [dateBooks],
                        ),
                      ),
                    ],
                  );
                }
                return ListView(
                  padding: const EdgeInsets.only(bottom: 80),
                  controller: controller,
                  children: [
                    dashboard,
                    chart,
                    const SizedBox(height: 20),
                    dateBooks,
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class SettingsBody extends StatelessWidget {
  const SettingsBody({
    required this.primary,
    required this.divider,
    required this.themeMode,
    required this.webdav,
    required this.more,
    required this.about,
    this.purchase,
    this.wordmarkStyle,
    this.wordmarkPadding = const EdgeInsets.fromLTRB(0, 60, 0, 20),
    this.groupRows,
    this.controller,
    super.key,
  });

  final Color primary;
  final TextStyle? wordmarkStyle;
  final EdgeInsetsGeometry wordmarkPadding;
  final Widget Function(Widget)? groupRows;
  final Widget divider, themeMode, webdav, more, about;
  final Widget? purchase;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: controller,
    padding: const EdgeInsets.only(bottom: 80),
    child: Column(
      children: [
        Padding(
          padding: wordmarkPadding,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Text(
                'Anx',
                style:
                    wordmarkStyle ??
                    TextStyle(
                      fontSize: 130,
                      fontWeight: FontWeight.bold,
                      color: primary,
                    ),
              ),
            ),
          ),
        ),
        if (groupRows case final group?) ...[
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 16),
            child: themeMode,
          ),
          group(
            Column(
              children: [
                webdav,
                divider,
                more,
                divider,
                if (purchase != null) ...[purchase!, divider],
                about,
              ],
            ),
          ),
        ] else ...[
          divider,
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 10, 8),
            child: themeMode,
          ),
          divider,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: webdav,
          ),
          divider,
          more,
          if (purchase != null) purchase!,
          about,
        ],
      ],
    ),
  );
}
