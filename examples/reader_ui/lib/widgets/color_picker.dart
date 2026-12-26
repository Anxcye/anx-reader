import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/cupertino.dart' show CupertinoTextField;
import 'package:flutter/widgets.dart';
import 'theme.dart';
import 'controls.dart';
import 'line_icon.dart';

class AnxColorPicker extends StatelessWidget {
  const AnxColorPicker({
    super.key,
    required this.value,
    required this.onChanged,
    required this.names,
    required this.hint,
    required this.applyLabel,
    required this.errorLabel,
    this.colors = swatches,
  }) : assert(colors.length == names.length);
  final List<Color> colors;
  final List<String> names;
  final String hint, applyLabel, errorLabel;
  final Color value;
  final ValueChanged<Color> onChanged;
  static const swatches = [
    Color(0xff147560),
    Color(0xff2764bf),
    Color(0xff7453b3),
    Color(0xffaa3d63),
    Color(0xffbd4c2c),
    Color(0xff97660b),
  ];

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final hex =
        '#${value.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) => Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 6,
            children: [
              for (final (i, color) in colors.indexed)
                AnxPress(
                  label: names[i],
                  selected: value == color,
                  onTap: () => onChanged(color),
                  child: SizedBox(
                    width: box.maxWidth < 264 ? box.maxWidth / 3 - .1 : 44,
                    height: 44,
                    child: Center(
                      child: Container(
                        width: 40,
                        height: 40,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            width: 1.6,
                            color: value == color
                                ? s.accent
                                : const Color(0x00000000),
                          ),
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: color,
                          ),
                          child: value == color
                              ? AnxLineIcon(
                                  AnxGlyph.check,
                                  size: 19,
                                  color: color.computeLuminance() > .18
                                      ? const Color(0xff000000)
                                      : const Color(0xffffffff),
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _HexColor(
          key: ValueKey(value),
          initial: hex,
          hint: hint,
          applyLabel: applyLabel,
          errorLabel: errorLabel,
          color: value,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _HexColor extends StatefulWidget {
  const _HexColor({
    required this.initial,
    required this.hint,
    required this.applyLabel,
    required this.errorLabel,
    required this.color,
    required this.onChanged,
    super.key,
  });
  final String initial, hint, applyLabel, errorLabel;
  final Color color;
  final ValueChanged<Color> onChanged;
  @override
  State<_HexColor> createState() => _HexColorState();
}

class _HexColorState extends State<_HexColor> {
  late final input = TextEditingController(text: widget.initial);
  bool invalid = false;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);

    void apply() {
      final hex = input.text.trim().replaceFirst(RegExp('^#'), '');
      if (!RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(hex)) {
        setState(() => invalid = true);
        return;
      }
      FocusScope.of(context).unfocus();
      setState(() => invalid = false);
      widget.onChanged(Color(0xff000000 | int.parse(hex, radix: 16)));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: CupertinoTextField(
                key: const ValueKey('theme-hex'),
                controller: input,
                prefix: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: widget.color,
                      border: Border.all(color: s.line),
                      borderRadius: s.corners(6, scale: .3),
                    ),
                  ),
                ),
                decoration: BoxDecoration(
                  color: s.canvas,
                  borderRadius: s.corners(20, scale: .78),
                  border: Border.all(color: invalid ? s.accent : s.line),
                ),
                style: type(15, color: s.text, weight: 560),
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                placeholder: widget.hint,
                placeholderStyle: type(13, color: s.secondary),
                onTapOutside: (_) => FocusScope.of(context).unfocus(),
                onSubmitted: (_) => apply(),
                onChanged: (_) {
                  if (invalid) setState(() => invalid = false);
                },
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
                cursorColor: s.accent,
                cursorOpacityAnimates: s.motion,
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: AnxButton(label: widget.applyLabel, onTap: apply),
            ),
          ],
        ),
        if (invalid) Text(widget.errorLabel, style: type(13, color: s.accent)),
      ],
    );
  }
}
