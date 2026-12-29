import 'package:flutter/services.dart';

/// The log the learner can export from Settings. Kept and written by Android
/// (CrashLog.kt). Never pass keys, and prompts or answers only to [path].
abstract final class AppLog {
  static const _channel = MethodChannel('app.tutor/app');

  static void add(String line) {
    _channel.invokeMethod<void>('log', line).ignore();
  }

  /// What the start chat and the path planning asked and got. It holds the
  /// learner's own words, so it has its own part in the report.
  static void path(String text) {
    _channel.invokeMethod<void>('pathLog', text).ignore();
  }

  /// Asks where to save the report. True once it is written.
  static Future<bool> export() async =>
      await _channel.invokeMethod<bool>('exportLog') ?? false;
}
