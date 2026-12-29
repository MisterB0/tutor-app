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

  /// The learner is done: [listen] answers with what was said so far.
  static Future<void> finish() => _send('finishListening');

  /// Closes the microphone and forgets what was said.
  static Future<void> cancel() => _send('cancelListening');

  static Future<void> _send(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on PlatformException {
      // Nothing was listening.
    } on MissingPluginException {
      // No speech input on this platform.
    }
  }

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
    return wanted.isNotEmpty &&
        heard.any((guess) {
          final plain = _plain(guess);
          return plain == wanted ||
              (_numbers[plain]?.contains(wanted) ?? false);
        });
  }

  /// Recognizers write a spoken number as digits.
  static const _numbers = {
    '1': ['일', '하나', 'いち', 'uno', 'one'],
    '2': ['이', '둘', 'に', 'dos', 'two'],
    '3': ['삼', '셋', 'さん', 'tres', 'three'],
    '4': ['사', '넷', 'よん', 'し', 'cuatro', 'four'],
    '5': ['오', '다섯', 'ご', 'cinco', 'five'],
    '6': ['육', '여섯', 'ろく', 'seis', 'six'],
    '7': ['칠', '일곱', 'なな', 'しち', 'siete', 'seven'],
    '8': ['팔', '여덟', 'はち', 'ocho', 'eight'],
    '9': ['구', '아홉', 'きゅう', 'く', 'nueve', 'nine'],
    '10': ['십', '열', 'じゅう', 'diez', 'ten'],
  };

  static final _noise = RegExp(r'''[\s。、？！?!.,'"…・¿¡]+''');

  static String _plain(String text) {
    var plain = text.toLowerCase().replaceAll(_noise, '');
    // Both sound the same, and the recognizer mixes them up.
    plain = plain.replaceAll('예요', '에요');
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
