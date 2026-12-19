import 'dart:async';

import 'package:anx_reader/utils/windows_close_handoff.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('duplicate and native callback closes do not rerun shutdown',
      (tester) async {
    final close = WindowsCloseHandoff();
    final preparation = Completer<void>();
    final calls = <String>[];
    Future<void> reenter() => close.run(
          prepare: () async => calls.add('duplicate cleanup'),
          handOff: () async => calls.add('duplicate handoff'),
          forceExit: () => calls.add('duplicate fallback'),
        );
    final first = close.run(
      prepare: () async {
        calls.add('cleanup');
        await preparation.future;
      },
      handOff: () async {
        calls.add('native close');
        await reenter();
      },
      forceExit: () => calls.add('fallback'),
    );
    await reenter();
    await tester.pump(const Duration(seconds: 4));
    expect(calls, ['cleanup']);

    preparation.complete();
    await first;
    await tester.pump(const Duration(milliseconds: 2999));
    expect(calls, ['cleanup', 'native close']);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(seconds: 4));
    expect(calls, ['cleanup', 'native close', 'fallback']);
  });

  testWidgets('handoff failure still leaves one fallback armed',
      (tester) async {
    final close = WindowsCloseHandoff();
    var fallbacks = 0;
    await expectLater(
      close.run(
        prepare: () async {},
        handOff: () async => throw StateError('mock native channel failure'),
        forceExit: () => fallbacks++,
      ),
      throwsStateError,
    );
    expect(fallbacks, 0);
    await tester.pump(const Duration(seconds: 3));
    expect(fallbacks, 1);
  });
}
