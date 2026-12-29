import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/data/backup.dart';
import 'package:tutor_app/data/backup_archive.dart';

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('backup'));
  tearDown(() => folder.deleteSync(recursive: true));

  final backup = Backup(
    schema: 10,
    createdAt: DateTime(2026, 12, 29),
    tables: {
      'messages': [
        {'id': 'm', 'content': 'two\nlines, "files":{ and ねこ'},
      ],
    },
  );
  File file(String name) => File('${folder.path}/$name');

  test('pictures travel one by one and older versions can read the file', () async {
    file('a.jpg').writeAsBytesSync([1, 2, 3]);
    file('b.jpg').writeAsBytesSync(List.filled(5000, 7));
    await BackupArchive.write(file('backup'), backup, [
      file('a.jpg'),
      file('missing.jpg'),
      file('b.jpg'),
    ]);
    final read = await BackupArchive.read(file('backup'), maxSchema: 10);
    expect(read.tables['messages'], backup.tables['messages']);
    expect(read.files, isEmpty);
    final pictures = await BackupArchive.pictures(file('backup')).toList();
    expect([for (final (name, _) in pictures) name], ['a.jpg', 'b.jpg']);
    expect(pictures.first.$2, [1, 2, 3]);
    expect(pictures.last.$2, hasLength(5000));

    final old = Backup.decode(file('backup').readAsStringSync(), maxSchema: 10);
    expect(old.files['a.jpg'], base64Encode([1, 2, 3]));
  });

  test('a backup without pictures and one from an older version', () async {
    await BackupArchive.write(file('none'), backup, const []);
    expect(await BackupArchive.pictures(file('none')).toList(), isEmpty);
    expect(
      (await BackupArchive.read(file('none'), maxSchema: 10)).files,
      isEmpty,
    );

    final old = Backup(
      schema: 10,
      createdAt: DateTime(2026),
      tables: const {},
      files: {'a.jpg': 'AAAA'},
    );
    file('old').writeAsStringSync(old.encode());
    final read = await BackupArchive.read(file('old'), maxSchema: 10);
    expect(read.files, {'a.jpg': 'AAAA'});
    expect(await BackupArchive.pictures(file('old')).toList(), isEmpty);
  });

  test('other files are refused', () async {
    file('empty').writeAsStringSync('');
    file('photo').writeAsBytesSync([255, 216, 255, 0]);
    for (final name in ['empty', 'photo']) {
      expect(
        () => BackupArchive.read(file(name), maxSchema: 10),
        throwsFormatException,
      );
    }
  });
}
