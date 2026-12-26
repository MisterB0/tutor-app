import 'package:flutter/services.dart';

import '../study/learning_language.dart';

/// Platform channel bridge to Android's built-in Text-To-Speech engine, which
/// reads in the language being learned.
class JapaneseTts {
  JapaneseTts._();

  static final JapaneseTts instance = JapaneseTts._();

  static const MethodChannel _channel = MethodChannel('app.tutor/tts');

  /// Returns `true` when [text] contains kana, kanji, or other Japanese script.
  ///
  /// Used to avoid sending plain English/romaji options to the Japanese voice.
  static bool containsJapanese(String text) {
    for (final rune in text.runes) {
      if ((rune >= 0x3041 && rune <= 0x3096) ||
          (rune >= 0x30A1 && rune <= 0x30F6) ||
          (rune >= 0x3400 && rune <= 0x9FFF) ||
          (rune >= 0xF900 && rune <= 0xFAFF)) {
        return true;
      }
    }
    return false;
  }

  /// Whether [text] is worth reading aloud: for Japanese only its own script,
  /// otherwise any text.
  static bool speakable(String text) => LearningLanguage.current.isJapanese
      ? containsJapanese(text)
      : text.trim().isNotEmpty;

  /// Speaks the given Japanese [text] (kanji, kana, or Japanese word/phrase).
  ///
  /// Returns `true` if speech playback started successfully.
  Future<bool> speak(String text, {bool slow = false}) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return false;
    try {
      final success = await _channel.invokeMethod<bool>('speak', {
        'text': cleaned,
        'slow': slow,
        'language': LearningLanguage.current.speechTag,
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
