import 'dart:io';

import 'package:flutter/services.dart';

import '../chat/chat_attachment.dart';

/// Opens the platform image picker and copies the chosen picture into the app's
/// private storage.
///
/// Android implements the channel; other platforms simply report that no
/// picker is available, which the UI turns into a friendly message.
abstract final class AttachmentPicker {
  static const MethodChannel _channel = MethodChannel('app.tutor/attachments');

  /// Returns the picked image, or `null` when the learner cancelled.
  static Future<ChatAttachment?> pickImage() async {
    final result = await _channel.invokeMethod<Object?>('pickImage');
    if (result is! Map) return null;
    final path = result['path'];
    if (path is! String || path.isEmpty) return null;
    final name = result['name'];
    return ChatAttachment(
      path: path,
      name: name is String && name.isNotEmpty ? name : path.split('/').last,
    );
  }

  /// Deletes a local private attachment file when no longer needed.
  static Future<void> deleteAttachmentFile(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}
