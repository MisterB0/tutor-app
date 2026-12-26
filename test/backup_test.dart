import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/data/backup.dart';

void main() {
  test('other learning languages travel with the backup', () {
    final read = Backup.decode(
      Backup(
        schema: 11,
        createdAt: DateTime(2026),
        tables: const {},
        languages: const {
          'ko': {
            'conversations': [
              {'id': 'c1'},
            ],
          },
        },
      ).encode(),
      maxSchema: 11,
    );
    expect(read.languages['ko']!['conversations'], [
      {'id': 'c1'},
    ]);
  });

  final backup = Backup(
    schema: 10,
    createdAt: DateTime(2026, 12, 26),
    tables: {
      'flashcards': [
        {'id': '1', 'front': 'ねこ', 'ease': 2.5, 'due_at': null},
      ],
    },
    files: {'a.jpg': 'AAAA'},
  );

  test('a backup reads back as it was written', () {
    final read = Backup.decode(backup.encode(), maxSchema: 10);
    expect(read.createdAt, backup.createdAt);
    expect(read.tables['flashcards'], backup.tables['flashcards']);
    expect(read.tables['messages'], isEmpty);
    expect(read.files, backup.files);
  });

  test('other files and newer backups are refused', () {
    for (final text in [
      'hello',
      '{}',
      '{"app":"tutor","format":1,"schema":10,"created_at":1,"tables":{"messages":[{"a":{}}]}}',
    ]) {
      expect(
        () => Backup.decode(text, maxSchema: 10),
        throwsFormatException,
        reason: text,
      );
    }
    expect(
      () => Backup.decode(backup.encode(), maxSchema: 9),
      throwsFormatException,
    );
  });

  test('a picture cannot be written outside its folder', () {
    final read = Backup.decode(
      Backup(
        schema: 10,
        createdAt: DateTime(2026),
        tables: const {},
        files: {'../x': 'AA', r'a\b': 'AA', '..': 'AA', 'ok.jpg': 'AA'},
      ).encode(),
      maxSchema: 10,
    );
    expect(read.files.keys, ['ok.jpg']);
  });
}
