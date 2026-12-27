import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/cupertino.dart' show CupertinoTextField;
import 'package:flutter/widgets.dart';

import 'controls.dart';
import 'material_surface.dart';
import 'line_icon.dart';
import 'theme.dart';

/// Keeps sibling demos in sync without sharing a composing region or focus.
class AnxSearchField extends StatefulWidget {
  const AnxSearchField({
    required this.query,
    this.strokeWidth = 1.75,
    this.autofocus = false,
    this.embedded = false,
    this.onKeyEvent,
    this.onSubmitted,
    required this.hint,
    required this.clearLabel,
    required this.onChanged,
    super.key,
  });
  final String query, hint, clearLabel;
  final bool autofocus, embedded;
  final FocusOnKeyEventCallback? onKeyEvent;
  final VoidCallback? onSubmitted;
  final double strokeWidth;
  final ValueChanged<String> onChanged;
  @override
  State<AnxSearchField> createState() => _AnxSearchFieldState();
}

class _AnxSearchFieldState extends State<AnxSearchField> {
  late final input = TextEditingController(text: widget.query);
  final focus = FocusNode();

  @override
  void initState() {
    super.initState();
    // A search shortcut may be invoked while a sibling already has focus.
    if (widget.autofocus) focus.requestFocus();
  }

  @override
  void didUpdateWidget(AnxSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (input.text != widget.query) {
      input.value = TextEditingValue(
        text: widget.query,
        selection: TextSelection.collapsed(offset: widget.query.length),
      );
    }
  }

  @override
  void dispose() {
    input.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return Focus(
      canRequestFocus: false,
      onKeyEvent: (node, event) {
        if (!input.value.composing.isCollapsed) return KeyEventResult.ignored;
        return widget.onKeyEvent?.call(node, event) ?? KeyEventResult.ignored;
      },
      child: ListenableBuilder(
        listenable: focus,
        builder: (context, _) {
          final radius = s.corners(24, scale: .8);
          final field = ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: CupertinoTextField(
              controller: input,

              focusNode: focus,
              onChanged: widget.onChanged,
              onSubmitted: (_) => widget.onSubmitted?.call(),
              onTapOutside: (_) => focus.unfocus(),
              cursorColor: s.accent,
              cursorOpacityAnimates: AnxMaterial.motion(context),
              textInputAction: TextInputAction.search,
              placeholder: widget.hint,
              placeholderStyle: type(15, color: s.secondary),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              style: type(15, color: s.text),
              decoration: BoxDecoration(
                color: widget.embedded
                    ? s.panel
                    : AnxMaterial.tint(context, opacity: s.dark ? .85 : .78),
                border: Border.all(
                  color: focus.hasFocus
                      ? s.accent
                      : s.ink
                      ? s.text
                      : s.line,
                  width: focus.hasFocus ? 2 : 1,
                ),
                borderRadius: radius,
              ),
              prefix: Padding(
                padding: const EdgeInsetsDirectional.only(start: 14),
                child: AnxLineIcon(
                  AnxGlyph.search,
                  strokeWidth: widget.strokeWidth,
                  color: s.secondary,
                  size: 21,
                ),
              ),
              suffix: widget.query.isEmpty
                  ? null
                  : AnxPress(
                      label: widget.clearLabel,
                      onTap: () => widget.onChanged(''),
                      child: SizedBox.square(
                        dimension: 44,
                        child: AnxLineIcon(
                          AnxGlyph.close,
                          strokeWidth: widget.strokeWidth,
                          size: 19,
                          color: s.text,
                        ),
                      ),
                    ),
            ),
          );
          // Embedded fields are painted on the parent overlay, not a second
          // backdrop pass. Only standalone search samples the page.
          return widget.embedded
              ? field
              : AnxMaterialBackdrop(
                  radius: radius,
                  band: 8,
                  bend: 4,
                  frost: 1,
                  diffusion: .3,
                  fallbackSigma: 8,
                  child: field,
                );
        },
      ),
    );
  }
}

class AnxChoiceRow extends StatelessWidget {
  const AnxChoiceRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.radio = false,
    this.wrapLabel = false,
    this.leading,
    super.key,
  });
  final String label;
  final bool selected, radio, wrapLabel;
  final Widget? leading;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: radio,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: AnxPress(
        label: label,
        selected: selected,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              AnxTween(
                selected ? 1 : 0,
                (v) => Container(
                  width: 21,
                  height: 21,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Color.lerp(s.panel, s.accent, v),
                    borderRadius: BorderRadius.circular(radio ? 12 : 7),
                    border: Border.all(
                      width: 1.6,
                      color: selected ? s.accent : s.secondary,
                    ),
                  ),
                  child: Transform.scale(
                    scale: v,
                    child: radio
                        ? Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: s.onAccent,
                            ),
                          )
                        : AnxLineIcon(
                            AnxGlyph.check,
                            size: 17,
                            strokeWidth: 2.75,
                            color: s.onAccent,
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              if (leading != null) ...[leading!, const SizedBox(width: 8)],
              Expanded(
                child: wrapLabel
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(label, style: type(15, color: s.text)),
                      )
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(label, style: type(15, color: s.text)),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AnxBadge extends StatelessWidget {
  const AnxBadge(this.label, {super.key, this.active = false});
  final String label;
  final bool active;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final fg = active
        ? (s.ink
              ? s.panel
              : s.dark
              ? const Color(0xff93f3bc)
              : const Color(0xff09623e))
        : s.text;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: s.ink ? Border.all(color: s.text) : null,
        color: active
            ? (s.ink
                  ? s.text
                  : s.dark
                  ? const Color(0xff103e32)
                  : const Color(0xffdcf7e8))
            : s.panel,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnxLineIcon(
            active ? AnxGlyph.check : AnxGlyph.clock,
            size: 16,
            color: fg,
            strokeWidth: 2,
          ),
          const SizedBox(width: 5),
          Text(label, style: type(13, weight: 620, color: fg)),
        ],
      ),
    );
  }
}
