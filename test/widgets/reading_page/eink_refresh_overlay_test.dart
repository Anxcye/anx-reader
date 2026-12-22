import 'dart:async';

import 'package:anx_reader/service/eink/eink_refresh_controller.dart';
import 'package:anx_reader/widgets/reading_page/eink_refresh_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('EInkRefreshOverlay flashes black -> white -> idle cleanly',
      (tester) async {
    final runner = EInkSoftRefreshRunner(
      whiteResetDuration: const Duration(milliseconds: 30),
    );
    addTearDown(runner.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              const Center(child: Text('Reader Content')),
              EInkRefreshOverlay(phaseListenable: runner.phaseNotifier),
            ],
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('eink-refresh-overlay-black')),
        findsNothing);
    expect(find.byKey(const ValueKey('eink-refresh-overlay-white')),
        findsNothing);

    final firstFuture =
        runner.trigger(blackDuration: const Duration(milliseconds: 80));
    // Re-entrant call while already flashing must be ignored (single-flight).
    unawaited(runner.trigger(blackDuration: const Duration(milliseconds: 80)));

    await tester.pump();
    expect(find.byKey(const ValueKey('eink-refresh-overlay-black')),
        findsOneWidget);

    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byKey(const ValueKey('eink-refresh-overlay-white')),
        findsOneWidget);

    await tester.pump(const Duration(milliseconds: 30));
    await firstFuture;

    expect(runner.phaseNotifier.value, EInkFlashPhase.idle);
    expect(find.byKey(const ValueKey('eink-refresh-overlay-black')),
        findsNothing);
    expect(find.byKey(const ValueKey('eink-refresh-overlay-white')),
        findsNothing);
  });
}
