import 'dart:async';

/// Hands a Windows close request back to the OS after app cleanup. The native
/// close can emit a second request while this first one is still in progress.
class WindowsCloseHandoff {
  bool _started = false;

  Future<void> run({
    required Future<void> Function() prepare,
    required Future<void> Function() handOff,
    required void Function() forceExit,
  }) async {
    if (_started) return;
    _started = true;
    await prepare();

    // The method channel may return even while the process is still alive.
    // Keep the fallback armed; an ordinary native exit destroys the isolate.
    Timer(const Duration(seconds: 3), forceExit);
    await handOff();
  }
}
