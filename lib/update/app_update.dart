import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../util/app_info.dart';

/// The newest GitHub release, when it is newer than this app.
class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.url,
    required this.size,
  });

  final String version;
  final Uri url;
  final int size;

  // Overridable, so a build can try the whole update against a local server.
  static const String _latest = String.fromEnvironment(
    'UPDATE_URL',
    defaultValue:
        'https://api.github.com/repos/MisterB0/tutor-app/releases/latest',
  );

  static bool isNewer(String candidate, String current) {
    List<int> parts(String v) => [
      for (final part in v.split('.')) int.tryParse(part) ?? 0,
      0,
      0,
      0,
    ];
    final a = parts(candidate), b = parts(current);
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  /// Reads GitHub's "latest release" answer. Null when there is nothing to do.
  static AppUpdate? parse(String body, {String current = appVersion}) {
    try {
      final release = jsonDecode(body) as Map<String, dynamic>;
      final version = (release['tag_name'] as String).replaceFirst('v', '');
      if (!isNewer(version, current)) return null;
      for (final asset in release['assets'] as List) {
        final map = asset as Map<String, dynamic>;
        if ((map['name'] as String).endsWith('.apk')) {
          return AppUpdate(
            version: version,
            url: Uri.parse(map['browser_download_url'] as String),
            size: map['size'] as int,
          );
        }
      }
    } catch (_) {
      // Not a release, for example GitHub's rate limit message.
    }
    return null;
  }

  /// Asks GitHub. Silent without a network.
  static Future<AppUpdate?> check() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(Uri.parse(_latest));
      request.headers.set(HttpHeaders.userAgentHeader, 'tutor-app');
      final response = await request.close();
      if (response.statusCode != 200) return null;
      return parse(await response.transform(utf8.decoder).join());
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  /// False opens Android's switch for installing apps; the caller tries again.
  static Future<bool> allowInstalls() async =>
      await const MethodChannel(
        'app.tutor/app',
      ).invokeMethod<bool>('allowInstalls') ??
      false;

  /// Downloads the APK and hands it to Android, which asks before installing
  /// and refuses a file signed with another key.
  Future<void> install(void Function(double progress) onProgress) async {
    final file = File('${Directory.systemTemp.path}/update.apk');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final response = await (await client.getUrl(url)).close();
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}', uri: url);
      }
      var received = 0;
      final sink = file.openWrite();
      try {
        await sink.addStream(
          response.timeout(const Duration(seconds: 30)).map((chunk) {
            received += chunk.length;
            onProgress(received / size);
            return chunk;
          }),
        );
      } finally {
        await sink.close();
      }
      if (received != size) throw const HttpException('Incomplete download');
      await const MethodChannel(
        'app.tutor/app',
      ).invokeMethod('installUpdate', file.path);
    } finally {
      client.close(force: true);
      // Android has its own copy by now.
      if (file.existsSync()) file.deleteSync();
    }
  }
}
