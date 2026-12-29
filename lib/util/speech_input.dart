import 'package:flutter/services.dart';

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
}
