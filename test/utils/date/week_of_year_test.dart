import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart' show navigatorKey;
import 'package:anx_reader/utils/date/week_of_year.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('weekOfYear follows ISO week numbers', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        locale: const Locale('en'),
        supportedLocales: L10n.supportedLocales,
        localizationsDelegates: L10n.localizationsDelegates,
        home: const SizedBox(),
      ),
    );
    await tester.pumpAndSettle();

    String week(int n) =>
        L10n.of(navigatorKey.currentContext!).commonNthWeek(n);

    expect(weekOfYear(DateTime(2024, 1, 1)), '2024-${week(1)}');
    expect(weekOfYear(DateTime(2026, 1, 1)), '2026-${week(1)}');
    expect(weekOfYear(DateTime(2026, 1, 5)), '2026-${week(2)}');
    expect(weekOfYear(DateTime(2026, 3, 30)), '2026-${week(14)}');
    expect(weekOfYear(DateTime(2026, 12, 28)), '2026-${week(53)}');
  });
}
