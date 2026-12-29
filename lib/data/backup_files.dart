import 'dart:io';

import 'package:flutter/services.dart';

/// The Android file dialogs for backups. The learner picks the place, which
/// can also be a cloud drive.
class BackupFiles {
  const BackupFiles();

  static const MethodChannel _channel = MethodChannel('app.tutor/app');

  /// False when the dialog was closed without saving.
  Future<bool> save(String name, File file) async =>
      await _channel.invokeMethod<bool>('saveFile', {
        'name': name,
        'path': file.path,
      }) ??
      false;

  /// A copy of the chosen file, or null when nothing was chosen. Delete it
  /// after use.
  Future<File?> open() async {
    final path = await _channel.invokeMethod<String>('openFile');
    return path == null ? null : File(path);
  }

  /// Starts the app again, so every screen reads the restored data.
  Future<void> restartApp() => _channel.invokeMethod<void>('restart');
}
