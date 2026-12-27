import 'dart:async';

import 'package:anx_reader/enums/reading_info.dart';
import 'package:anx_reader/models/reading_info.dart';
import 'package:anx_reader/page/book_player/minute_clock.dart';
import 'package:anx_reader/page/book_player/reading_info_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iconsx_plus/iconsx_plus.dart';

const _platform = MethodChannel('dev.fluttercommunity.plus/battery');
const _batterySlots = ReadingInfoModel(
  header: ReadingInfoSectionModel(left: ReadingInfoEnum.battery),
  footer: ReadingInfoSectionModel(
    left: ReadingInfoEnum.batteryAndTime,
    center: ReadingInfoEnum.chapterProgress,
    right: ReadingInfoEnum.bookProgress,
  ),
);
const _textOnly = ReadingInfoModel(
  footer: ReadingInfoSectionModel(
    left: ReadingInfoEnum.time,
    center: ReadingInfoEnum.chapterProgress,
    right: ReadingInfoEnum.bookProgress,
  ),
);

Widget _reader({
  ReadingInfoModel settings = _batterySlots,
  int page = 2,
  double progress = 0.42,
}) =>
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 280,
            height: 150,
            child: ReadingInfoBar(
              settings: settings,
              color: Colors.black,
              chapterTitle: 'Test chapter',
              chapterPage: page,
              chapterPages: 7,
              bookProgress: progress,
            ),
          ),
        ),
      ),
    );

void _mock(Future<Object?> Function(MethodCall)? handler) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_platform, handler);
}

final _icon = find.byIcon(HeroIcons.battery_0);

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  // MinuteClock has a delayed first tick; let it see that it was disposed.
  await tester.pump(const Duration(minutes: 1));
  expect(tester.takeException(), isNull);
}

void main() {
  tearDown(() => _mock(null));

  testWidgets('Windows battery read failure hides only battery and backs off',
      (tester) async {
    var calls = 0;
    _mock((call) async {
      expect(call.method, 'getBatteryLevel');
      if (++calls == 1) {
        throw PlatformException(
            code: '0', message: 'GetSystemPowerStatus() failed');
      }
      return 0;
    });
    await tester.pumpWidget(_reader());
    await tester.pump();
    expect(calls, 1);
    expect(_icon, findsNothing);
    expect(find.byType(MinuteClock), findsOneWidget);
    expect(find.text('2/7'), findsOneWidget);
    expect(find.text('42.00%'), findsOneWidget);
    expect(tester.takeException(), isNull);

    for (var page = 3; page <= 7; page++) {
      await tester.pumpWidget(_reader(page: page, progress: 0.61));
    }
    await tester.pump(const Duration(minutes: 4, seconds: 59));
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(calls, 2);
    expect(_icon, findsNWidgets(2));
    expect(find.text('0'), findsNWidgets(2));
    expect(find.text('7/7'), findsOneWidget);
    expect(find.text('61.00%'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('missing plugin hides battery and stops polling', (tester) async {
    var calls = 0;
    _mock((call) async {
      calls++;
      throw MissingPluginException();
    });
    await tester.pumpWidget(_reader());
    await tester.pump();
    await tester.pumpWidget(_reader(page: 3));
    await tester.pump(const Duration(minutes: 6));
    expect(calls, 1);
    expect(_icon, findsNothing);
    expect(find.byType(MinuteClock), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _unmount(tester);
  });

  testWidgets('macOS non-int battery response (TypeError) hides battery safely',
      (tester) async {
    var calls = 0;
    _mock((call) async {
      expect(call.method, 'getBatteryLevel');
      calls++;
      return 'Battery info unavailable';
    });
    await tester.pumpWidget(_reader());
    await tester.pump();
    expect(calls, 1);
    expect(_icon, findsNothing);
    expect(find.byType(MinuteClock), findsOneWidget);
    expect(find.text('2/7'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(minutes: 4, seconds: 59));
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(calls, 2);
    expect(_icon, findsNothing);
    expect(tester.takeException(), isNull);
    await _unmount(tester);
  });

  testWidgets('unexpected battery read error hides battery without crashing',
      (tester) async {
    var calls = 0;
    _mock((call) async {
      if (++calls == 1) throw StateError('UPower unavailable');
      return 72;
    });
    await tester.pumpWidget(_reader());
    await tester.pump();
    expect(calls, 1);
    expect(_icon, findsNothing);
    expect(find.byType(MinuteClock), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(minutes: 4, seconds: 59));
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(calls, 2);
    expect(find.text('72'), findsNWidgets(2));
    await _unmount(tester);
  });

  testWidgets('explicit re-enable retries an unavailable battery plugin',
      (tester) async {
    var calls = 0;
    _mock((_) async {
      if (++calls == 1) throw MissingPluginException();
      return 52;
    });
    await tester.pumpWidget(_reader());
    await tester.pump();
    expect(calls, 1);
    await tester.pump(const Duration(minutes: 10));
    expect(calls, 1);
    await tester.pumpWidget(_reader(settings: _textOnly));
    await tester.pumpWidget(_reader());
    await tester.pump();
    expect(calls, 2);
    expect(find.text('52'), findsNWidgets(2));
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    expect(calls, 3);
    await _unmount(tester);
  });

  testWidgets('all slots share an in-flight query and later refresh',
      (tester) async {
    var calls = 0;
    final first = Completer<int>();
    _mock((call) async => ++calls == 1 ? first.future : 63);
    await tester.pumpWidget(_reader());
    await tester.pumpWidget(_reader(page: 3));
    await tester.pump(const Duration(minutes: 1));
    expect(calls, 1);

    first.complete(75);
    await tester.pump();
    await tester.pump();
    expect(_icon, findsNWidgets(2));
    expect(find.text('75'), findsNWidgets(2));
    await tester.pumpWidget(_reader(page: 4));
    await tester.pump(const Duration(seconds: 59));
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(calls, 2);
    expect(find.text('63'), findsNWidgets(2));
    expect(find.text('4/7'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('no battery slot means no query; disabling cancels polling',
      (tester) async {
    var calls = 0;
    _mock((_) async {
      calls++;
      return 100;
    });
    await tester.pumpWidget(_reader(settings: _textOnly));
    await tester.pump(const Duration(minutes: 5));
    expect(calls, 0);
    expect(_icon, findsNothing);
    await tester.pumpWidget(_reader());
    await tester.pump();
    expect(calls, 1);
    expect(find.text('100'), findsNWidgets(2));

    await tester.pumpWidget(_reader(settings: _textOnly, page: 3));
    await tester.pump(const Duration(minutes: 5));
    expect(calls, 1);
    expect(_icon, findsNothing);
    await _unmount(tester);
  });

  testWidgets('invalid native sentinel is not displayed as a battery level',
      (tester) async {
    var calls = 0;
    _mock((_) async => ++calls == 1 ? 255 : 48);
    await tester.pumpWidget(_reader());
    await tester.pump();
    expect(_icon, findsNothing);
    expect(find.text('255'), findsNothing);
    await tester.pump(const Duration(minutes: 5));
    await tester.pump();
    expect(calls, 2);
    expect(find.text('48'), findsNWidgets(2));
    await _unmount(tester);
  });

  testWidgets('leaving the reader during a native read does not leak a timer',
      (tester) async {
    final reading = Completer<int>();
    var calls = 0;
    _mock((_) async {
      calls++;
      return reading.future;
    });
    await tester.pumpWidget(_reader());
    await tester.pumpWidget(const SizedBox.shrink());
    reading.complete(63);
    await tester.pump(const Duration(minutes: 6));
    expect(calls, 1);
    expect(tester.takeException(), isNull);
  });
}
