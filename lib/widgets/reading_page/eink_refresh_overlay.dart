import 'package:anx_reader/service/eink/eink_refresh_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Single-flight coordinator for universal software E-ink anti-ghosting flash:
/// briefly paints an opaque black frame followed by an opaque white frame so
/// electrophoretic particles reset cleanly without stacking concurrent flashes.
class EInkSoftRefreshRunner {
  EInkSoftRefreshRunner({
    ValueNotifier<EInkFlashPhase>? phaseNotifier,
    this.whiteResetDuration = const Duration(milliseconds: 32),
  }) : phaseNotifier = phaseNotifier ?? ValueNotifier(EInkFlashPhase.idle);

  final ValueNotifier<EInkFlashPhase> phaseNotifier;
  final Duration whiteResetDuration;

  bool _isRunning = false;
  bool _disposed = false;

  bool get isRunning => _isRunning;

  Future<void> trigger({
    Duration blackDuration = const Duration(milliseconds: 80),
  }) async {
    if (_isRunning || _disposed) return;
    _isRunning = true;
    try {
      phaseNotifier.value = EInkFlashPhase.black;
      await Future<void>.delayed(blackDuration);
      if (_disposed) return;
      phaseNotifier.value = EInkFlashPhase.white;
      await Future<void>.delayed(whiteResetDuration);
    } finally {
      _isRunning = false;
      if (!_disposed) {
        phaseNotifier.value = EInkFlashPhase.idle;
      }
    }
  }

  void dispose() {
    _disposed = true;
    phaseNotifier.dispose();
  }
}

/// Zero-overhead full-screen flash overlay mounted at the top of the reader
/// stack. Renders nothing while idle and ignores all pointer events.
class EInkRefreshOverlay extends StatelessWidget {
  const EInkRefreshOverlay({
    super.key,
    required this.phaseListenable,
  });

  final ValueListenable<EInkFlashPhase> phaseListenable;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<EInkFlashPhase>(
      valueListenable: phaseListenable,
      builder: (context, phase, _) {
        if (phase == EInkFlashPhase.idle) {
          return const SizedBox.shrink();
        }
        return Positioned.fill(
          child: IgnorePointer(
            ignoring: true,
            child: ColoredBox(
              key: ValueKey('eink-refresh-overlay-${phase.name}'),
              color:
                  phase == EInkFlashPhase.black ? Colors.black : Colors.white,
            ),
          ),
        );
      },
    );
  }
}
