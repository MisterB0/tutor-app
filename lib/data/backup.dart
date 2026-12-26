import 'dart:convert';

/// The backup file: one JSON document with the learner's database rows and the
/// pictures attached to chats.
///
/// Not part of it: API keys and external providers (they stay on the device),
/// downloaded models and the dictionary (both can be downloaded again).
class Backup {
  const Backup({
    required this.schema,
    required this.createdAt,
    required this.tables,
    this.files = const {},
  });

  /// Database version the rows were written with.
  final int schema;
  final DateTime createdAt;

  /// Rows by table name.
  final Map<String, List<Map<String, Object?>>> tables;

  /// Attached pictures by file name, base64 encoded.
  final Map<String, String> files;

  static const int format = 1;

  /// The tables a backup carries, parents before their children so that rows
  /// can be inserted in this order and deleted in the reverse one.
  static const List<String> tableNames = [
    'app_settings',
    'learning_days',
    'conversations',
    'messages',
    'flashcard_sets',
    'flashcards',
    'quiz_sets',
    'quiz_questions',
    'quiz_attempts',
    'kana_progress',
    'path_lessons',
    'path_word_stats',
    'path_lesson_attempts',
    'path_sessions',
  ];

  /// Settings that belong to this device. A backup file could otherwise point
  /// a stored API key at another server.
  static const Set<String> deviceSettings = {
    'external_api_connections',
    'external_api_enabled',
  };

  String encode() => jsonEncode({
    'app': 'tutor',
    'format': format,
    'schema': schema,
    'created_at': createdAt.millisecondsSinceEpoch,
    'tables': tables,
    'files': files,
  });

  /// Reads a backup made by a database no newer than [maxSchema]. Throws a
  /// [FormatException] for anything else; its message is a translation key.
  static Backup decode(String text, {required int maxSchema}) {
    const notABackup = FormatException('This file is not a Tutor backup.');
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw notABackup;
    }
    if (json is! Map || json['app'] != 'tutor') throw notABackup;
    final schema = json['schema'];
    final created = json['created_at'];
    final tables = json['tables'];
    final files = json['files'];
    if (json['format'] is! int ||
        schema is! int ||
        created is! int ||
        tables is! Map) {
      throw notABackup;
    }
    if (json['format'] as int > format || schema > maxSchema) {
      throw const FormatException(
        'This backup was made with a newer version of Tutor. Update the app first.',
      );
    }
    final parsed = <String, List<Map<String, Object?>>>{};
    for (final name in tableNames) {
      final rows = tables[name] ?? const [];
      if (rows is! List) throw notABackup;
      parsed[name] = [
        for (final row in rows)
          if (row is Map &&
              row.values.every(
                (v) => v == null || v is num || v is String,
              ))
            Map<String, Object?>.from(row)
          else
            throw notABackup,
      ];
    }
    return Backup(
      schema: schema,
      createdAt: DateTime.fromMillisecondsSinceEpoch(created),
      tables: parsed,
      files: {
        if (files is Map)
          for (final MapEntry(:key, :value) in files.entries)
            if (key is String && value is String && isFileName(key)) key: value,
      },
    );
  }

  /// A plain file name, so a backup cannot write outside its folder.
  static bool isFileName(String name) =>
      name.isNotEmpty &&
      name != '.' &&
      name != '..' &&
      !name.contains('/') &&
      !name.contains(r'\');
}
