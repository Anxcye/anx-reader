import 'package:flutter/material.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;

Widget highlightDigit(BuildContext context, String str, TextStyle textStyle,
    TextStyle digitStyle) {
  final String beforeDigit = str.split(RegExp(r'\d')).first;
  final String digit = str.replaceAll(RegExp(r'[^0-9]'), '');
  if (digit.isEmpty) return Text(str, style: textStyle);
  final String afterDigit = str.split(RegExp(r'\d')).last;

  final textTheme = DefaultTextStyle.of(context).style;
  if (ui.AnxTheme.maybeOf(context) != null &&
      '$beforeDigit$digit$afterDigit' == str &&
      int.tryParse(digit)?.toString() == digit) {
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: beforeDigit, style: textStyle),
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: ui.AnxNumber(int.parse(digit),
              style: textTheme.merge(digitStyle)),
        ),
        TextSpan(text: afterDigit, style: textStyle),
      ]),
      textAlign: TextAlign.center,
    );
  }

  return RichText(
    text: TextSpan(
      style: DefaultTextStyle.of(context).style,
      children: <TextSpan>[
        TextSpan(text: beforeDigit, style: textStyle),
        TextSpan(text: digit, style: digitStyle),
        TextSpan(text: afterDigit, style: textStyle),
      ],
    ),
    textAlign: TextAlign.center,
  );
}
