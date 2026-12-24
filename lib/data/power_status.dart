import 'package:flutter/services.dart';

/// Battery state, used to keep background work off a nearly empty phone.
class PowerStatus {
  const PowerStatus({required this.level, required this.charging});

  /// Battery level in percent.
  final int level;
  final bool charging;

  static const MethodChannel _channel = MethodChannel('app.tutor/power');

  /// Null when the platform cannot tell (tests, desktop).
  static Future<PowerStatus?> read() async {
    try {
      final state = await _channel.invokeMapMethod<String, Object?>(
        'getPowerState',
      );
      final level = state?['level'];
      if (level is! int || level < 0) return null;
      return PowerStatus(level: level, charging: state?['charging'] == true);
    } catch (_) {
      return null;
    }
  }
}
