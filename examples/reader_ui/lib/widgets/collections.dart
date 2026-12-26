import 'package:flutter/widgets.dart';
import 'controls.dart';
import 'line_icon.dart';
import 'theme.dart';
import 'indicators.dart';

/// The platform adapter owns file handles. The preview keeps names only.
typedef AnxFileDropBuilder =
    Widget Function(
      Widget child,
      ValueChanged<bool> hover,
      ValueChanged<List<String>> drop,
    );

class AnxFileField extends StatefulWidget {
  const AnxFileField({
    super.key,
    required this.label,
    required this.errorLabel,
    required this.onPick,
    required this.onChanged,
    this.dropBuilder,
  });
  final String label, errorLabel;
  final Future<List<String>> Function() onPick;
  final ValueChanged<List<String>> onChanged;
  final AnxFileDropBuilder? dropBuilder;

  @override
  State<AnxFileField> createState() => _FileFieldState();
}

class _FileFieldState extends State<AnxFileField> {
  bool hover = false, busy = false, failed = false;
  Future<void> pick() async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    List<String> files;
    try {
      files = await widget.onPick();
    } catch (_) {
      if (mounted) setState(() => failed = true);
      return;
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted && files.isNotEmpty) widget.onChanged(files);
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final child = AnxPress(
      label: widget.label,
      onTap: busy ? null : pick,
      child: AnxTween(
        hover ? 1 : 0,
        (t) => Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: s.tint(.035 + .08 * t),
            borderRadius: s.corners(18),
            border: Border.all(
              color: hover ? s.accent : s.line,
              width: hover ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              AnxLineIcon(AnxGlyph.upload, color: s.accent, size: 24),
              const SizedBox(height: 6),
              Text(
                widget.label,
                textAlign: TextAlign.center,
                style: type(14, color: s.text, weight: 600),
              ),
              if (busy)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: AnxProgress(label: widget.label),
                ),
              if (failed)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    widget.errorLabel,
                    style: type(13, color: s.secondary),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return widget.dropBuilder?.call(child, (v) => setState(() => hover = v), (
          files,
        ) {
          setState(() {
            hover = false;
            failed = false;
          });
          if (!busy && files.isNotEmpty) widget.onChanged(files);
        }) ??
        child;
  }
}

/// Rows are built on demand. Drag a handle to reorder, or long press the
/// row body to group it with another row. The owner commits both operations.
class AnxSortableList<T extends Object> extends StatelessWidget {
  const AnxSortableList({
    super.key,
    required this.items,
    required this.label,
    required this.itemBuilder,
    required this.onReorder,
    this.onGroup,
    this.controller,
  });
  final List<T> items;
  final String Function(T) label;
  final Widget Function(BuildContext, T) itemBuilder;
  final ReorderCallback onReorder;
  final void Function(T source, T target)? onGroup;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    Widget row(BuildContext context, int index) {
      final item = items[index];
      void move(int delta) => onReorder(index, index + delta);
      final body = itemBuilder(context, item);
      Widget content = body;
      if (onGroup != null) {
        content = DragTarget<_GroupDrag<T>>(
          onWillAcceptWithDetails: (d) =>
              identical(d.data.owner, items) && d.data.item != item,
          onAcceptWithDetails: (d) => onGroup!(d.data.item, item),
          builder: (_, candidates, _) => LongPressDraggable<_GroupDrag<T>>(
            data: _GroupDrag(items, item),
            feedback: Container(
              padding: const EdgeInsets.all(14),
              constraints: const BoxConstraints(maxWidth: 220),
              decoration: BoxDecoration(
                color: s.accent,
                borderRadius: s.corners(16),
              ),
              child: Text(label(item), style: type(14, color: s.onAccent)),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: candidates.isEmpty
                    ? null
                    : Border.all(color: s.accent, width: 2),
                borderRadius: s.corners(12),
              ),
              child: body,
            ),
          ),
        );
      }
      Widget step(int delta, AnxGlyph glyph) {
        final to = index + delta;
        return AnxPress(
          label: '${label(item)} · ${to + 1}',
          onTap: to >= 0 && to < items.length ? () => move(delta) : null,
          child: SizedBox.square(
            dimension: 44,
            child: Center(child: AnxLineIcon(glyph, size: 18, color: s.text)),
          ),
        );
      }

      return Container(
        key: ValueKey(item),
        color: s.panel,
        child: Row(
          children: [
            Expanded(child: content),
            if (s.motion)
              ReorderableDragStartListener(
                index: index,
                child: Semantics(
                  label: label(item),
                  value: '${index + 1}',
                  increasedValue: index + 1 < items.length
                      ? '${index + 2}'
                      : null,
                  decreasedValue: index > 0 ? '$index' : null,
                  onIncrease: index + 1 < items.length ? () => move(1) : null,
                  onDecrease: index > 0 ? () => move(-1) : null,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: SizedBox.square(
                      dimension: 44,
                      child: Center(
                        child: AnxLineIcon(
                          AnxGlyph.handle,
                          size: 20,
                          color: s.secondary,
                        ),
                      ),
                    ),
                  ),
                ),
              )
            else ...[
              step(-1, AnxGlyph.up),
              step(1, AnxGlyph.down),
            ],
          ],
        ),
      );
    }

    if (!s.motion) {
      return ListView.builder(
        controller: controller,
        primary: false,
        itemCount: items.length,
        itemBuilder: row,
      );
    }
    return ReorderableList(
      controller: controller,
      primary: false,
      itemCount: items.length,
      itemBuilder: row,
      onReorderItem: onReorder,
      proxyDecorator: (child, index, animation) => AnxTheme(
        display: s.display,
        motion: s.motion,
        dark: s.dark,
        accentColor: s.accentColor,
        cornerRadius: s.cornerRadius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: s.corners(14),
            boxShadow: const [
              BoxShadow(
                color: Color(0x22000000),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(borderRadius: s.corners(14), child: child),
        ),
      ),
    );
  }
}

class _GroupDrag<T> {
  const _GroupDrag(this.owner, this.item);
  final Object owner;
  final T item;
}
