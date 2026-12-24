import 'package:flutter/services.dart';

/// Keeps secrets encrypted with a key that never leaves the Android Keystore.
/// They are not part of the database or the settings.
class SecretStore {
  const SecretStore();

  static const MethodChannel _channel = MethodChannel('app.tutor/secrets');

  /// Null when nothing is stored or it can no longer be decrypted, for example
  /// after a backup was restored on another phone.
  Future<String?> read(String name) =>
      _channel.invokeMethod<String>('read', {'name': name});

  Future<void> write(String name, String value) =>
      _channel.invokeMethod<void>('write', {'name': name, 'value': value});

  Future<void> delete(String name) =>
      _channel.invokeMethod<void>('delete', {'name': name});
}
