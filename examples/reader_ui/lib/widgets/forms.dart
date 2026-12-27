import 'package:flutter/cupertino.dart' show CupertinoTextField;
import 'package:flutter/widgets.dart';
import 'package:flutter/material.dart' show Tooltip, TooltipTriggerMode;

import 'controls.dart';
import 'fields.dart';
import 'line_icon.dart';
import 'popover.dart';
import 'theme.dart';

class AnxMultiSegments<T extends Object> extends StatelessWidget {
  const AnxMultiSegments({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.allowEmpty = true,
  });

  final Map<T, String> options;
  final Set<T> selected;
  final bool allowEmpty;
  final ValueChanged<Set<T>> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: s.canvas,
        borderRadius: s.corners(24),
        border: Border.all(color: s.line),
      ),
      child: Row(
        children: [
          for (final entry in options.entries)
            Expanded(
              child: Builder(
                builder: (context) {
                  final active = selected.contains(entry.key);
                  return AnxPress(
                    label: entry.value,
                    selected: active,
                    radius: 20,
                    onTap: active && !allowEmpty && selected.length == 1
                        ? null
                        : () {
                            final next = {...selected};
                            if (!next.add(entry.key)) next.remove(entry.key);
                            onChanged(next);
                          },
                    child: AnxTween(
                      active ? 1 : 0,
                      (t) => Container(
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Color.lerp(s.canvas, s.accent, t),
                          borderRadius: s.corners(20),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            entry.value,
                            style: type(
                              14,
                              weight: 600,
                              color: Color.lerp(s.text, s.onAccent, t),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// A controlled selection field with the same material, keyboard navigation and
/// dismissal behavior as the library's other popovers.
class AnxDropdown<T extends Object> extends StatelessWidget {
  const AnxDropdown({
    super.key,
    required this.label,
    required this.closeLabel,
    required this.options,
    required this.value,
    required this.onChanged,
    this.showLabel = false,
    this.singleLineAnchor = false,
    this.description,
    this.optionGlyphs = const {},
    this.actionOptions = const {},
    this.minMenuWidth = 240,
  });

  final String label, closeLabel;
  final String? description;
  final Map<T, String> options;
  final Map<T, AnxGlyph> optionGlyphs;

  /// Entries that invoke an action rather than select a value.
  final Set<T> actionOptions;
  final T? value;
  final ValueChanged<T>? onChanged;
  final bool showLabel;

  /// For aligned, side-by-side fields only; leaves menu options unconstrained.
  final bool singleLineAnchor;
  final double minMenuWidth;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final text = options[value] ?? label;
    final enabled = onChanged != null && options.isNotEmpty;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : 274.0;
        return SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showLabel) ...[
                Text(
                  label,
                  maxLines: singleLineAnchor ? 1 : null,
                  overflow: singleLineAnchor ? TextOverflow.ellipsis : null,
                  style: type(13, color: s.secondary, weight: 600),
                ),
                const SizedBox(height: 6),
              ],
              AnxPopover(
                label: label,
                dismissLabel: closeLabel,
                showDismissButton: true,
                width: width < minMenuWidth ? minMenuWidth : width,
                preferredHeight: (options.length * 52 + 74)
                    .clamp(110, 360)
                    .toDouble(),
                anchorBuilder: (context, open) {
                  final field = AnxPress(
                    label: value == null ? label : '$label · $text',
                    onTap: enabled ? open : null,
                    radius: 16,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: s.canvas,
                        borderRadius: s.corners(16),
                        border: Border.all(color: s.line),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              text,
                              maxLines: singleLineAnchor ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: type(
                                15,
                                color: enabled ? s.text : s.secondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          AnxLineIcon(
                            AnxGlyph.down,
                            size: 18,
                            color: s.secondary,
                          ),
                        ],
                      ),
                    ),
                  );
                  // The full label/value remains in the button semantics.
                  // On pointer hover, offer a full-text tooltip without
                  // taking over the normal tap/long-press gesture.
                  return singleLineAnchor
                      ? Tooltip(
                          message: value == null ? label : '$label · $text',
                          excludeFromSemantics: true,
                          triggerMode: TooltipTriggerMode.manual,
                          child: field,
                        )
                      : field;
                },
                contentBuilder: (context, close) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final entry in options.entries)
                        if (actionOptions.contains(entry.key))
                          AnxPress(
                            label: entry.value,
                            onTap: () {
                              close();
                              onChanged?.call(entry.key);
                            },
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 44),
                              child: Row(
                                children: [
                                  if (optionGlyphs[entry.key] != null) ...[
                                    SizedBox(
                                      width: 21,
                                      child: Center(
                                        child: AnxLineIcon(
                                          optionGlyphs[entry.key]!,
                                          size: 18,
                                          color: s.secondary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                  ],
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      child: Text(
                                        entry.value,
                                        style: type(15, color: s.text),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          AnxChoiceRow(
                            label: entry.value,
                            radio: true,
                            wrapLabel: true,
                            leading: optionGlyphs[entry.key] == null
                                ? null
                                : AnxLineIcon(
                                    optionGlyphs[entry.key]!,
                                    size: 18,
                                    color: s.secondary,
                                  ),
                            selected: value == entry.key,
                            onTap: () {
                              close();
                              if (value != entry.key) {
                                onChanged?.call(entry.key);
                              }
                            },
                          ),
                    ],
                  ),
                ),
              ),
              if (description != null) ...[
                const SizedBox(height: 6),
                Text(description!, style: type(12, color: s.secondary)),
              ],
            ],
          ),
        );
      },
    );
  }
}

class AnxTextFormField extends FormField<String> {
  AnxTextFormField({
    super.key,
    required String label,
    String? hint,
    String initialValue = '',
    super.validator,
    super.onSaved,
    super.enabled,
    super.autovalidateMode = AutovalidateMode.onUserInteraction,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
    TextInputType? keyboardType,
    bool obscureText = false,
    bool autofocus = false,
    int maxLines = 1,
    int? maxLength,
    Widget? suffix,
  }) : super(
         initialValue: initialValue,
         builder: (field) {
           final state = field as AnxTextFormFieldState;
           final s = AnxTheme.of(state.context);
           final error = s.ink
               ? s.text
               : s.dark
               ? const Color(0xffffa4a4)
               : const Color(0xffad3041);
           return Column(
             crossAxisAlignment: CrossAxisAlignment.stretch,
             children: [
               Text(label, style: type(13, color: s.secondary, weight: 600)),
               const SizedBox(height: 6),
               ListenableBuilder(
                 listenable: state.focus,
                 builder: (_, child) => CupertinoTextField(
                   enabled: field.widget.enabled,
                   controller: state._input,
                   focusNode: state.focus,
                   autofocus: autofocus,
                   obscureText: obscureText,
                   maxLines: obscureText ? 1 : maxLines,
                   maxLength: maxLength,
                   keyboardType: keyboardType,
                   suffix: suffix,
                   placeholder: hint,
                   placeholderStyle: type(15, color: s.secondary),
                   style: type(15, color: s.text),
                   cursorColor: s.accent,
                   cursorOpacityAnimates: s.motion,
                   padding: const EdgeInsets.symmetric(
                     horizontal: 14,
                     vertical: 13,
                   ),
                   onTapOutside: (_) => state.focus.unfocus(),
                   decoration: BoxDecoration(
                     color: s.canvas,
                     borderRadius: s.corners(16),
                     border: Border.all(
                       color: field.hasError
                           ? error
                           : state.focus.hasFocus
                           ? s.accent
                           : s.line,
                       width: state.focus.hasFocus ? 1.6 : 1,
                     ),
                   ),
                   onChanged: (value) {
                     field.didChange(value);
                     onChanged?.call(value);
                   },
                   onSubmitted: onSubmitted,
                 ),
               ),
               if (maxLength != null)
                 Padding(
                   padding: const EdgeInsets.only(top: 4),
                   child: Text(
                     '${field.value?.characters.length ?? 0}/$maxLength',
                     textAlign: TextAlign.end,
                     style: type(12, color: s.secondary),
                   ),
                 ),
               if (field.hasError)
                 Padding(
                   padding: const EdgeInsets.only(top: 6),
                   child: Semantics(
                     liveRegion: true,
                     child: Text(
                       field.errorText!,
                       style: type(13, color: error),
                     ),
                   ),
                 ),
             ],
           );
         },
       );
  @override
  AnxTextFormFieldState createState() => AnxTextFormFieldState();
}

class AnxTextFormFieldState extends FormFieldState<String> {
  late final _input = TextEditingController(text: widget.initialValue);
  final focus = FocusNode();

  /// Used by template editors. Preserve the caret after replacing a selection.
  void insertText(String text) {
    final selection = _input.selection;
    final start = selection.isValid ? selection.start : _input.text.length;
    final end = selection.isValid ? selection.end : start;
    final updated = _input.text.replaceRange(start, end, text);
    _input.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + text.length),
    );
    didChange(updated);
    focus.requestFocus();
  }

  @override
  void didChange(String? value) {
    if (_input.text != (value ?? '')) _input.text = value ?? '';
    super.didChange(value);
  }

  @override
  void reset() {
    super.reset();
    _input.text = value ?? '';
  }

  @override
  void dispose() {
    _input.dispose();
    focus.dispose();
    super.dispose();
  }
}

class AnxTagEditor extends StatefulWidget {
  const AnxTagEditor({
    super.key,
    required this.tags,
    required this.onChanged,
    required this.label,
    required this.addLabel,
    required this.removeLabel,
    required this.duplicateError,
  });
  final List<String> tags;
  final ValueChanged<List<String>> onChanged;
  final String label, addLabel, removeLabel, duplicateError;
  @override
  State<AnxTagEditor> createState() => _TagEditorState();
}

class _TagEditorState extends State<AnxTagEditor> {
  final field = GlobalKey<FormFieldState<String>>();
  void add() {
    final state = field.currentState!;
    final text = state.value!.trim();
    if (text.isEmpty || !state.validate()) return;
    state.reset();
    widget.onChanged([...widget.tags, text]);
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnxTextFormField(
          key: field,
          label: widget.label,
          hint: widget.addLabel,
          validator: (v) =>
              widget.tags.contains(v?.trim()) ? widget.duplicateError : null,
          onSubmitted: (_) => add(),
          suffix: AnxPress(
            label: widget.addLabel,
            onTap: add,
            child: SizedBox.square(
              dimension: 44,
              child: Center(
                child: AnxLineIcon(AnxGlyph.add, size: 20, color: s.accent),
              ),
            ),
          ),
        ),
        if (widget.tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in widget.tags)
                  AnxPress(
                    label: '${widget.removeLabel} · $tag',
                    onTap: () =>
                        widget.onChanged([...widget.tags]..remove(tag)),
                    child: Container(
                      decoration: BoxDecoration(
                        color: s.tint(.09),
                        borderRadius: s.corners(16),
                        border: s.ink ? Border.all(color: s.text) : null,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(tag, style: type(14, color: s.accent)),
                          ),
                          const SizedBox(width: 6),
                          AnxLineIcon(
                            AnxGlyph.close,
                            size: 14,
                            color: s.accent,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
