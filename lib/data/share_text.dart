import 'package:flutter/services.dart';

/// Opens the Android share sheet with plain text. Falls back to the clipboard
/// when no native share handler is available.
class ShareText {
  ShareText._();

  static const MethodChannel _channel = MethodChannel('app.tutur/share');

  /// Returns true when the native share sheet opened.
  static Future<bool> share({
    required String title,
    required String text,
  }) async {
    try {
      final shared = await _channel.invokeMethod<bool>('shareText', {
        'title': title,
        'text': text,
      });
      if (shared == true) return true;
    } on MissingPluginException {
      // Fall through to the clipboard.
    } catch (_) {
      // Fall through to the clipboard.
    }
    await Clipboard.setData(ClipboardData(text: text));
    return false;
  }
}
