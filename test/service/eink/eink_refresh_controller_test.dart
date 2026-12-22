import 'package:anx_reader/service/eink/eink_refresh_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EInkRefreshController', () {
    test('does not trigger on initial book load', () {
      final controller = EInkRefreshController();

      final reason = controller.recordPageTurn(
        chapterHref: 'chapter1.xhtml',
        hasLargeImage: true,
        interval: 5,
        refreshOnChapterChange: true,
        refreshAfterImage: true,
      );

      expect(reason, isNull);
      expect(controller.hasInitialized, isTrue);
      expect(controller.turnsSinceRefresh, 0);
      expect(controller.previousPageHadLargeImage, isTrue);
    });

    test('triggers after N page turns and resets counter', () {
      final controller = EInkRefreshController();

      // Seed initial page
      controller.recordPageTurn(
        chapterHref: 'ch1.xhtml',
        hasLargeImage: false,
        interval: 3,
        refreshOnChapterChange: true,
        refreshAfterImage: true,
      );

      expect(
        controller.recordPageTurn(
          chapterHref: 'ch1.xhtml',
          hasLargeImage: false,
          interval: 3,
          refreshOnChapterChange: true,
          refreshAfterImage: true,
        ),
        isNull,
      );
      expect(controller.turnsSinceRefresh, 1);

      expect(
        controller.recordPageTurn(
          chapterHref: 'ch1.xhtml',
          hasLargeImage: false,
          interval: 3,
          refreshOnChapterChange: true,
          refreshAfterImage: true,
        ),
        isNull,
      );
      expect(controller.turnsSinceRefresh, 2);

      expect(
        controller.recordPageTurn(
          chapterHref: 'ch1.xhtml',
          hasLargeImage: false,
          interval: 3,
          refreshOnChapterChange: true,
          refreshAfterImage: true,
        ),
        EInkRefreshReason.pageInterval,
      );
      expect(controller.turnsSinceRefresh, 0);
    });

    test('disables periodic refresh when interval is 0', () {
      final controller = EInkRefreshController();
      controller.recordPageTurn(
        chapterHref: 'ch1.xhtml',
        hasLargeImage: false,
        interval: 0,
        refreshOnChapterChange: false,
        refreshAfterImage: false,
      );

      for (var i = 0; i < 25; i++) {
        final reason = controller.recordPageTurn(
          chapterHref: 'ch1.xhtml',
          hasLargeImage: false,
          interval: 0,
          refreshOnChapterChange: false,
          refreshAfterImage: false,
        );
        expect(reason, isNull);
      }
    });

    test('triggers on chapter change and resets interval counter', () {
      final controller = EInkRefreshController();
      controller.recordPageTurn(
        chapterHref: 'ch1.xhtml',
        hasLargeImage: false,
        interval: 10,
        refreshOnChapterChange: true,
        refreshAfterImage: true,
      );
      controller.recordPageTurn(
        chapterHref: 'ch1.xhtml',
        hasLargeImage: false,
        interval: 10,
        refreshOnChapterChange: true,
        refreshAfterImage: true,
      );
      expect(controller.turnsSinceRefresh, 1);

      final reason = controller.recordPageTurn(
        chapterHref: 'ch2.xhtml',
        hasLargeImage: false,
        interval: 10,
        refreshOnChapterChange: true,
        refreshAfterImage: true,
      );

      expect(reason, EInkRefreshReason.chapterChange);
      expect(controller.turnsSinceRefresh, 0);
      expect(controller.lastChapterHref, 'ch2.xhtml');
    });

    test('triggers when leaving a page with a large image', () {
      final controller = EInkRefreshController();
      // Initial text page
      controller.recordPageTurn(
        chapterHref: 'ch1.xhtml',
        hasLargeImage: false,
        interval: 10,
        refreshOnChapterChange: true,
        refreshAfterImage: true,
      );

      // Arrive on illustration page -> should not flash immediately
      final onImage = controller.recordPageTurn(
        chapterHref: 'ch1.xhtml',
        hasLargeImage: true,
        interval: 10,
        refreshOnChapterChange: true,
        refreshAfterImage: true,
      );
      expect(onImage, isNull);

      // Turn away from illustration page -> should clear image ghosting
      final afterImage = controller.recordPageTurn(
        chapterHref: 'ch1.xhtml',
        hasLargeImage: false,
        interval: 10,
        refreshOnChapterChange: true,
        refreshAfterImage: true,
      );
      expect(afterImage, EInkRefreshReason.afterImage);
      expect(controller.turnsSinceRefresh, 0);
    });

    test('manual refresh resets pending turn counter', () {
      final controller = EInkRefreshController();
      controller.recordPageTurn(
        chapterHref: 'ch1.xhtml',
        hasLargeImage: false,
        interval: 5,
        refreshOnChapterChange: false,
        refreshAfterImage: false,
      );
      for (var i = 0; i < 4; i++) {
        controller.recordPageTurn(
          chapterHref: 'ch1.xhtml',
          hasLargeImage: false,
          interval: 5,
          refreshOnChapterChange: false,
          refreshAfterImage: false,
        );
      }
      expect(controller.turnsSinceRefresh, 4);

      controller.recordManualRefresh();
      expect(controller.turnsSinceRefresh, 0);

      final next = controller.recordPageTurn(
        chapterHref: 'ch1.xhtml',
        hasLargeImage: false,
        interval: 5,
        refreshOnChapterChange: false,
        refreshAfterImage: false,
      );
      expect(next, isNull);
      expect(controller.turnsSinceRefresh, 1);
    });
  });
}
