import 'package:flutter/services.dart';

import '../path/furigana.dart';

/// Speech recognition on the phone (`SpeechInput.kt`).
abstract final class SpeechInput {
  static const MethodChannel _channel = MethodChannel('app.tutor/app');

  /// The guesses for one spoken sentence, best first. Throws a
  /// [PlatformException] whose code says why nothing could be heard.
  static Future<List<String>> listen(String languageTag) async =>
      await _channel.invokeListMethod<String>('listen', {
        'language': languageTag,
      }) ??
      const [];

  /// `installed`, `pending`, `missing`, `unsupported`, or `unknown` where the
  /// phone does not say.
  static Future<String> status(String languageTag) async {
    try {
      return await _channel.invokeMethod<String>('speechStatus', {
            'language': languageTag,
          }) ??
          'unknown';
    } on PlatformException {
      return 'unknown';
    } on MissingPluginException {
      return 'unknown';
    }
  }

  /// Asks Android to fetch the offline pack for [languageTag]. False when this
  /// phone cannot be asked.
  static Future<bool> download(String languageTag) async {
    try {
      return await _channel.invokeMethod<bool>('downloadSpeech', {
            'language': languageTag,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// True when one of [heard] is [expected], ignoring punctuation, spaces and
  /// whether the recognizer wrote kana or kanji.
  static bool matches(String expected, List<String> heard) {
    final wanted = _plain(expected);
    return wanted.isNotEmpty && heard.any((guess) => _plain(guess) == wanted);
  }

  static final _noise = RegExp(r'''[\s。、？！?!.,'"…・¿¡]+''');

  static String _plain(String text) {
    var plain = text.toLowerCase().replaceAll(_noise, '');
    // Longest kanji first, so 学校 is not read as two single characters.
    for (final MapEntry(:key, :value) in _byKanji) {
      plain = plain.replaceAll(value, key);
    }
    // Katakana to hiragana.
    return String.fromCharCodes([
      for (final code in plain.codeUnits)
        code >= 0x30A1 && code <= 0x30F6 ? code - 0x60 : code,
    ]);
  }

  static final _byKanji = Furigana.words.entries.toList()
    ..sort((a, b) => b.value.length - a.value.length);
}
