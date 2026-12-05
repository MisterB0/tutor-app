import 'package:flutter/services.dart';

/// Asks Android whether the active network is Wi-Fi (or Ethernet).
///
/// Returns null when the platform channel is unavailable (tests, desktop), so
/// callers can choose to allow the action instead of blocking it.
class NetworkStatus {
  NetworkStatus._();

  static const MethodChannel _channel = MethodChannel('app.tutur/network');

  static Future<bool?> isWifiConnected() async {
    try {
      return await _channel.invokeMethod<bool>('isWifiConnected');
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }
}
