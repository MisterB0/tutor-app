import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'backup.dart';

/// A [Backup] as a file. The pictures are written and read one at a time, each
/// on its own line, because all of them together may not fit in memory. The
/// result is still the one JSON document older versions of the app read.
abstract final class BackupArchive {
  static const _filesStart = '"files":{';

  static Future<void> write(
    File target,
    Backup backup,
    Iterable<File> pictures,
  ) async {
    final sink = target.openWrite();
    try {
      final head = backup.encode();
      // The pictures are the last entry: "files":{} and the closing brace.
      sink.write(head.substring(0, head.length - '}}'.length));
      var first = true;
      for (final picture in pictures) {
        if (!await picture.exists()) continue;
        sink
          ..write(first ? '\n' : ',\n')
          ..write(jsonEncode(p.basename(picture.path)))
          ..write(':"')
          ..write(base64Encode(await picture.readAsBytes()))
          ..write('"');
        first = false;
        await sink.flush();
      }
      sink.write('\n}}');
      await sink.flush();
    } finally {
      await sink.close();
    }
  }

  static Stream<String> _lines(File source) => source
      .openRead()
      .transform(utf8.decoder)
      .transform(const LineSplitter());

  /// Everything but the pictures, except for a backup from an older version,
  /// which has them in [Backup.files].
  static Future<Backup> read(File source, {required int maxSchema}) async {
    const notABackup = FormatException('This file is not a Tutor backup.');
    final String first;
    try {
      first = await _lines(source).first;
    } on FormatException {
      throw notABackup; // not even text
    } on StateError {
      throw notABackup; // empty
    }
    return Backup.decode(
      first.endsWith(_filesStart)
          ? '$first}}'
          : await source.readAsString(),
      maxSchema: maxSchema,
    );
  }

  /// The pictures of a file written by [write], one after the other.
  static Stream<(String, List<int>)> pictures(File source) async* {
    var inFiles = false;
    await for (var line in _lines(source)) {
      if (!inFiles) {
        if (!line.endsWith(_filesStart)) return;
        inFiles = true;
        continue;
      }
      if (line == '}}') return;
      if (line.endsWith(',')) line = line.substring(0, line.length - 1);
      final entry = jsonDecode('{$line}') as Map<String, dynamic>;
      final MapEntry(:key, :value) = entry.entries.single;
      if (Backup.isFileName(key)) yield (key, base64Decode(value as String));
    }
  }
}
