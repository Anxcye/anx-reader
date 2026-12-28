import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:flutter/cupertino.dart';

String weekOfYear(DateTime date) {
  BuildContext context = navigatorKey.currentContext!;
  // The Thursday of an ISO week determines its year. Compare civil dates
  // in UTC so a clock change cannot shorten a week.
  final thursday = DateTime.utc(
      date.year, date.month, date.day + DateTime.thursday - date.weekday);
  final week = thursday.difference(DateTime.utc(thursday.year)).inDays ~/ 7 + 1;
  return '${thursday.year}-${L10n.of(context).commonNthWeek(week)}';
}
