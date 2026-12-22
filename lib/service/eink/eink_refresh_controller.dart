import 'package:anx_reader/utils/platform_utils.dart';
import 'package:flutter/services.dart';

enum EInkRefreshReason {
  pageInterval,
  chapterChange,
  afterImage,
  manual,
}

enum EInkFlashPhase {
  idle,
  black,
  white,
}

class EInkDeviceInfo {
  const EInkDeviceInfo({
    this.manufacturer = '',
    this.brand = '',
    this.model = '',
    this.device = '',
    this.isLikelyEInk = false,
    this.nativeDriver = 'none',
  });

  final String manufacturer;
  final String brand;
  final String model;
  final String device;
  final bool isLikelyEInk;
  final String nativeDriver;

  bool get hasNativeDriver => nativeDriver.isNotEmpty && nativeDriver != 'none';

  factory EInkDeviceInfo.fromMap(Map<Object?, Object?> map) {
    return EInkDeviceInfo(
      manufacturer: map['manufacturer']?.toString() ?? '',
      brand: map['brand']?.toString() ?? '',
      model: map['model']?.toString() ?? '',
      device: map['device']?.toString() ?? '',
      isLikelyEInk: map['isLikelyEInk'] == true,
      nativeDriver: map['nativeDriver']?.toString() ?? 'none',
    );
  }
}

/// Pure, testable state machine deciding when an E-ink full refresh should run
/// to clear ghosting across page turns, chapter transitions, and image pages.
class EInkRefreshController {
  bool _hasInitialized = false;
  int _turnsSinceRefresh = 0;
  String _lastChapterHref = '';
  bool _previousPageHadLargeImage = false;

  int get turnsSinceRefresh => _turnsSinceRefresh;
  String get lastChapterHref => _lastChapterHref;
  bool get previousPageHadLargeImage => _previousPageHadLargeImage;
  bool get hasInitialized => _hasInitialized;

  void reset() {
    _hasInitialized = false;
    _turnsSinceRefresh = 0;
    _lastChapterHref = '';
    _previousPageHadLargeImage = false;
  }

  void recordManualRefresh() {
    _turnsSinceRefresh = 0;
  }

  /// Evaluates a relocation/page-turn event and returns the refresh reason if
  /// a full refresh should be triggered, or `null` otherwise.
  EInkRefreshReason? recordPageTurn({
    required String chapterHref,
    required bool hasLargeImage,
    required int interval,
    required bool refreshOnChapterChange,
    required bool refreshAfterImage,
  }) {
    if (!_hasInitialized) {
      _hasInitialized = true;
      _lastChapterHref = chapterHref;
      _previousPageHadLargeImage = hasLargeImage;
      _turnsSinceRefresh = 0;
      return null;
    }

    final chapterChanged =
        chapterHref.isNotEmpty &&
        _lastChapterHref.isNotEmpty &&
        chapterHref != _lastChapterHref;
    final leftLargeImagePage = _previousPageHadLargeImage;

    _lastChapterHref = chapterHref;
    _previousPageHadLargeImage = hasLargeImage;

    if (refreshOnChapterChange && chapterChanged) {
      _turnsSinceRefresh = 0;
      return EInkRefreshReason.chapterChange;
    }

    if (refreshAfterImage && leftLargeImagePage) {
      _turnsSinceRefresh = 0;
      return EInkRefreshReason.afterImage;
    }

    _turnsSinceRefresh += 1;
    if (interval > 0 && _turnsSinceRefresh >= interval) {
      _turnsSinceRefresh = 0;
      return EInkRefreshReason.pageInterval;
    }

    return null;
  }
}

/// Platform channel wrapper for Android native EPD full refresh with safe
/// fallback on unsupported devices and non-Android platforms.
class EInkPlatformChannel {
  EInkPlatformChannel._();

  static const MethodChannel _channel = MethodChannel(
    'com.anxcye.anx_reader/eink_refresh',
  );

  static EInkDeviceInfo? _cachedDeviceInfo;

  static Future<EInkDeviceInfo> getDeviceInfo() async {
    if (_cachedDeviceInfo != null) return _cachedDeviceInfo!;
    if (!AnxPlatform.isAndroid) {
      _cachedDeviceInfo = const EInkDeviceInfo();
      return _cachedDeviceInfo!;
    }
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'getDeviceInfo',
      );
      _cachedDeviceInfo = result != null
          ? EInkDeviceInfo.fromMap(result)
          : const EInkDeviceInfo();
    } catch (_) {
      _cachedDeviceInfo = const EInkDeviceInfo();
    }
    return _cachedDeviceInfo!;
  }

  /// Attempts native hardware full refresh on Android. Returns `true` only if a
  /// native EPD driver confirmed it handled the refresh.
  static Future<bool> tryNativeFullRefresh() async {
    if (!AnxPlatform.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'triggerFullRefresh',
      );
      return result?['handled'] == true;
    } catch (_) {
      return false;
    }
  }
}
