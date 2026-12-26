import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

enum PageTurningType {
  none,
  next,
  prev,
  menu,
}

extension PageTurningGlyph on PageTurningType {
  ui.AnxGlyph get glyph => switch (this) {
        PageTurningType.prev => ui.AnxGlyph.back,
        PageTurningType.next => ui.AnxGlyph.forward,
        PageTurningType.menu => ui.AnxGlyph.menu,
        PageTurningType.none => ui.AnxGlyph.close,
      };
}

Widget getPageTurningDiagram(
  BuildContext context,
  List<PageTurningType> types,
  List<int> iconPosition,
  bool selected,
  VoidCallback onTap,
  String label,
) {
  final s = ui.AnxTheme.of(context);
  Color fill(PageTurningType type) => switch (type) {
        PageTurningType.none => s.canvas,
        PageTurningType.menu => s.track,
        PageTurningType.prev => s.tint(.10),
        PageTurningType.next => s.tint(.24),
      };
  return ui.AnxPress(
    label: label,
    selected: selected,
    radius: 14,
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        borderRadius: s.corners(14),
        border: Border.all(
            color: selected ? s.accent : s.line, width: selected ? 2 : 1),
      ),
      child: ClipRRect(
          borderRadius: s.corners(8),
          child: Column(
            children: [
              for (var row = 0; row < 3; row++)
                Expanded(
                    child: Row(children: [
                  for (var index = row * 3; index < row * 3 + 3; index++)
                    Expanded(
                        child: ColoredBox(
                      color: fill(types[index]),
                      child: Center(
                          child: s.ink || iconPosition.contains(index)
                              ? ui.AnxLineIcon(types[index].glyph,
                                  size: s.ink ? 12 : 14, color: s.text)
                              : null),
                    )),
                ])),
            ],
          )),
    ),
  );
}
