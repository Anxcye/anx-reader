import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:anx_reader/widgets/reading_page/more_settings/page_turning/diagram.dart';
import 'package:flutter/material.dart';

class PageTurnDropdown extends StatelessWidget {
  const PageTurnDropdown({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final PageTurningType value;
  final ValueChanged<PageTurningType> onChanged;

  String _getLabel(BuildContext context, PageTurningType type) {
    switch (type) {
      case PageTurningType.none:
        return L10n.of(context).pageTurnActionNone;
      case PageTurningType.prev:
        return L10n.of(context).pageTurnActionPrev;
      case PageTurningType.next:
        return L10n.of(context).pageTurnActionNext;
      case PageTurningType.menu:
        return L10n.of(context).pageTurnActionMenu;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ui.AnxTheme.of(context);
    final label = _getLabel(context, value);
    return ui.AnxContextMenu(
      label: label,
      closeLabel: MaterialLocalizations.of(context).closeButtonTooltip,
      items: [
        for (final type in PageTurningType.values)
          ui.AnxMenuItem(
              _getLabel(context, type), type.glyph, () => onChanged(type)),
      ],
      anchorBuilder: (context, open) => ui.AnxPress(
        onTap: open,
        label: label,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: s.ink ? s.panel : s.tint(.08),
            border: Border.all(color: s.line),
            borderRadius: s.corners(12),
          ),
          child: LayoutBuilder(
              builder: (_, box) => Row(children: [
                    Expanded(
                        child: Text(label,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: s.text))),
                    if (box.maxWidth >= 68)
                      ui.AnxLineIcon(ui.AnxGlyph.down,
                          color: s.secondary, size: 14),
                  ])),
        ),
      ),
    );
  }
}
