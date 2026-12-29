import 'package:flutter/material.dart';

/// The global settings page already scrolls its sections. Only the bounded
/// tabs in the reader dialog need their own lazy viewport.
class ReadingSettingsList extends StatelessWidget {
  const ReadingSettingsList({
    super.key,
    required this.padding,
    required this.children,
  });

  final EdgeInsets padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.hasBoundedHeight) {
        return ListView(primary: false, padding: padding, children: children);
      }
      return Padding(
        padding: padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    });
  }
}
