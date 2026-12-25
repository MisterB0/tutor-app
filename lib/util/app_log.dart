import 'package:flutter/services.dart';

/// The log the learner can export from Settings. Kept and written by Android
/// (CrashLog.kt). Never pass prompts, answers or keys.
abstract final class AppLog {
  static const _channel = MethodChannel('app.tutor/app');

  static void add(String line) {
    _channel.invokeMethod<void>('log', line).ignore();
  }

  /// Asks where to save the report. True once it is written.
  static Future<bool> export() async =>
      await _channel.invokeMethod<bool>('exportLog') ?? false;
}
