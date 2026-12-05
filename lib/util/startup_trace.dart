import 'package:flutter/foundation.dart';

/// Tiny startup profiler. Look for `[startup]` lines in `adb logcat -s flutter`
/// to see where launch time goes.
abstract final class StartupTrace {
  static final Stopwatch _clock = Stopwatch()..start();

  static void mark(String label) {
    debugPrint('[startup] ${_clock.elapsedMilliseconds} ms  $label');
  }
}
