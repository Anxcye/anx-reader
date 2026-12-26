import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

/// Keep expansion local to a message while new tokens arrive.
class ThinkingPanel extends StatefulWidget {
  const ThinkingPanel({super.key, required this.children});
  final List<Widget> children;
  @override
  State<ThinkingPanel> createState() => _ThinkingPanelState();
}

class _ThinkingPanelState extends State<ThinkingPanel> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) =>
      ReaderComponentTheme.ensure(context, Builder(builder: (context) {
        final theme = ui.AnxTheme.of(context);
        return ui.AnxDisclosure(
          label: L10n.of(context).aiThinkingHint,
          expanded: expanded,
          onChanged: (v) => setState(() => expanded = v),
          child: Container(
            padding: const EdgeInsetsDirectional.only(start: 14, bottom: 8),
            decoration: BoxDecoration(
                border: BorderDirectional(
                    start: BorderSide(
                        color: theme.ink ? theme.text : theme.track,
                        width: 2))),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: widget.children),
          ),
        );
      }));
}
