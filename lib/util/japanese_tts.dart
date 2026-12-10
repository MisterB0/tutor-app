import 'package:flutter/services.dart';

/// Platform channel bridge to Android's built-in Japanese Text-To-Speech engine.
class JapaneseTts {
  JapaneseTts._();

  static final JapaneseTts instance = JapaneseTts._();

  static const MethodChannel _channel = MethodChannel('app.tutur/tts');

  /// Speaks the given Japanese [text] (kanji, kana, or Japanese word/phrase).
  ///
  /// Returns `true` if speech playback started successfully.
  Future<bool> speak(String text) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return false;
    try {
      final success = await _channel.invokeMethod<bool>('speak', {
        'text': cleaned,
      });
      return success ?? false;
    } on MissingPluginException {
      // Graceful fallback for non-Android / tests / desktop
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Stops any currently playing TTS audio output.
  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {}
  }

  /// Returns `true` if Japanese voice data is available on the device.
  Future<bool> isAvailable() async {
    try {
      final available = await _channel.invokeMethod<bool>('isAvailable');
      return available ?? false;
    } catch (_) {
      return false;
    }
  }
}
