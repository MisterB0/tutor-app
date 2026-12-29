import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../chat/chat_attachment.dart';
import 'backup.dart';
import '../dictionary/japanese_query.dart';
import '../study/learning_language.dart';
import '../path/path_models.dart';
import '../study/spaced_repetition.dart';
import '../util/streak_stats.dart';

/// Compact summary of the learner's vocabulary state derived from SM-2
/// flashcard progress, injected into the tutor system prompt for context.
class LearnerVocabularySnapshot {
  const LearnerVocabularySnapshot({
    required this.totalCount,
    required this.masteredCount,
    required this.learningCount,
    required this.dueCount,
    required this.masteredSamples,
    required this.learningOrDueSamples,
  });

  final int totalCount;
  final int masteredCount;
  final int learningCount;
  final int dueCount;
  final List<String> masteredSamples;
  final List<String> learningOrDueSamples;
}

/// SM-2 Spaced Repetition progress record for a single Kana character.
class KanaProgress {
  const KanaProgress({
    required this.char,
    required this.mode,
    this.dueAt,
    this.intervalDays = 0,
    this.ease = 2.5,
    this.reps = 0,
    this.lapses = 0,
    this.reviewedAt,
  });

  final String char;
  final String mode; // 'recognize' | 'write'
  final DateTime? dueAt;
  final double intervalDays;
  final double ease;
  final int reps;
  final int lapses;
  final DateTime? reviewedAt;

  bool isDue([DateTime? now]) {
    final reference = now ?? DateTime.now();
    return dueAt == null || !dueAt!.isAfter(reference);
  }

  bool get isMastered => intervalDays >= 1.0;
}

/// Lightweight learner profile notes edited by the user or dynamically updated
/// by the tutor AI tool so the tutor can tailor explanations to goals, level,
/// grammar focus, and recurring mistakes.
class LearnerProfileNotes {
  const LearnerProfileNotes({
    this.targetGoal = '',
    this.currentLevel = '',
    this.grammarFocus = '',
    this.recurringMistakes = '',
  });

  final String targetGoal;
  final String currentLevel;
  final String grammarFocus;
  final String recurringMistakes;

  bool get isEmpty =>
      targetGoal.trim().isEmpty &&
      currentLevel.trim().isEmpty &&
      grammarFocus.trim().isEmpty &&
      recurringMistakes.trim().isEmpty;

  LearnerProfileNotes copyWith({
    String? targetGoal,
    String? currentLevel,
    String? grammarFocus,
    String? recurringMistakes,
  }) {
    return LearnerProfileNotes(
      targetGoal: targetGoal ?? this.targetGoal,
      currentLevel: currentLevel ?? this.currentLevel,
      grammarFocus: grammarFocus ?? this.grammarFocus,
      recurringMistakes: recurringMistakes ?? this.recurringMistakes,
    );
  }

  LearnerProfileNotes mergeWith({
    String? targetGoal,
    String? currentLevel,
    String? grammarFocus,
    String? recurringMistakes,
  }) {
    bool isInvalid(String? val) {
      if (val == null) return true;
      final t = val.trim().toLowerCase();
      return t.isEmpty || t == 'null' || t == 'none' || t == 'unchanged';
    }

    return LearnerProfileNotes(
      targetGoal: isInvalid(targetGoal) ? this.targetGoal : targetGoal!.trim(),
      currentLevel: isInvalid(currentLevel)
          ? this.currentLevel
          : currentLevel!.trim(),
      grammarFocus: isInvalid(grammarFocus)
          ? this.grammarFocus
          : grammarFocus!.trim(),
      recurringMistakes: isInvalid(recurringMistakes)
          ? this.recurringMistakes
          : recurringMistakes!.trim(),
    );
  }

  Map<String, String> toMap() => {
    'learner_goal': targetGoal,
    'learner_level': currentLevel,
    'learner_grammar_focus': grammarFocus,
    'learner_recurring_mistakes': recurringMistakes,
  };

  factory LearnerProfileNotes.fromMap(Map<String, String> map) {
    return LearnerProfileNotes(
      targetGoal: map['learner_goal'] ?? map['targetGoal'] ?? '',
      currentLevel: map['learner_level'] ?? map['currentLevel'] ?? '',
      grammarFocus: map['learner_grammar_focus'] ?? map['grammarFocus'] ?? '',
      recurringMistakes:
          map['learner_recurring_mistakes'] ?? map['recurringMistakes'] ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LearnerProfileNotes &&
          runtimeType == other.runtimeType &&
          targetGoal == other.targetGoal &&
          currentLevel == other.currentLevel &&
          grammarFocus == other.grammarFocus &&
          recurringMistakes == other.recurringMistakes;

  @override
  int get hashCode =>
      targetGoal.hashCode ^
      currentLevel.hashCode ^
      grammarFocus.hashCode ^
      recurringMistakes.hashCode;
}

class LocalLearningStore {
  LocalLearningStore._(this._db, this._main);

  static const int _schemaVersion = 12;
  int get schemaVersion => _schemaVersion;

  /// Chats, cards and progress of the language being learned.
  final Database _db;

  /// The Japanese database, which also holds the settings of the app. The same
  /// object as [_db] while Japanese is being learned.
  final Database _main;

  static const _mainFile = 'tutor_learning.db';
  static String _fileFor(LearningLanguage language) => language.isJapanese
      ? _mainFile
      : 'tutor_learning_${language.code}.db';

  /// Settings that describe the learner of one language, not the app.
  static const _perLanguageSettings = {
    'learner_goal',
    'learner_level',
    'learner_grammar_focus',
    'learner_recurring_mistakes',
    'system_prompt',
    // Where the learner started on this language's path.
    'path_placement_done',
    'path_start_unit',
    'path_interests',
    'path_notes',
    'path_unit_order',
    'path_order_for',
    'path_goal',
  };
  Database _settingsFor(String key) =>
      _perLanguageSettings.contains(key) ? _db : _main;

  static Future<LocalLearningStore>? _instance;

  static Future<LocalLearningStore> open() =>
      _instance ??= _open().onError<Object>((error, stackTrace) {
        // Do not cache a failed open; the next call may succeed.
        _instance = null;
        Error.throwWithStackTrace(error, stackTrace);
      });

  static Future<LocalLearningStore> _open() async {
    final main = await _openFile(_mainFile);
    final row = await main.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: ['learning_language'],
    );
    final language = LearningLanguage.fromCode(
      row.firstOrNull?['value'] as String?,
    );
    LearningLanguage.current = language;
    return LocalLearningStore._(
      language.isJapanese ? main : await _openFile(_fileFor(language)),
      main,
    );
  }

  static Future<Database> _openFile(String file) async {
    final databasePath = await getDatabasesPath();
    return openDatabase(
      p.join(databasePath, file),
      version: _schemaVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE conversations (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            summary TEXT,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE messages (
            id TEXT PRIMARY KEY,
            conversation_id TEXT NOT NULL,
            role TEXT NOT NULL,
            content TEXT NOT NULL,
            tool_name TEXT,
            activity_set_id TEXT,
            activity_link_label TEXT,
            attachments_json TEXT,
            is_compaction_marker INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL,
            FOREIGN KEY(conversation_id) REFERENCES conversations(id) ON DELETE CASCADE
          )
        ''');
        await db.execute(
          'CREATE INDEX messages_conversation ON messages(conversation_id, created_at)',
        );
        await db.execute('''
          CREATE TABLE flashcard_sets (
            id TEXT PRIMARY KEY,
            conversation_id TEXT,
            title TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            FOREIGN KEY(conversation_id) REFERENCES conversations(id) ON DELETE SET NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE flashcards (
            id TEXT PRIMARY KEY,
            set_id TEXT NOT NULL,
            front TEXT NOT NULL,
            back TEXT NOT NULL,
            position INTEGER NOT NULL,
            known INTEGER NOT NULL DEFAULT 0,
            due_at INTEGER,
            interval_days REAL NOT NULL DEFAULT 0,
            ease REAL NOT NULL DEFAULT 2.5,
            reps INTEGER NOT NULL DEFAULT 0,
            lapses INTEGER NOT NULL DEFAULT 0,
            reviewed_at INTEGER,
            word_id TEXT,
            FOREIGN KEY(set_id) REFERENCES flashcard_sets(id) ON DELETE CASCADE
          )
        ''');
        await db.execute('CREATE INDEX flashcards_due ON flashcards(due_at)');
        await db.execute('CREATE INDEX flashcards_word ON flashcards(word_id)');
        await db.execute('''
          CREATE TABLE quiz_sets (
            id TEXT PRIMARY KEY,
            conversation_id TEXT,
            title TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            FOREIGN KEY(conversation_id) REFERENCES conversations(id) ON DELETE SET NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE quiz_questions (
            id TEXT PRIMARY KEY,
            set_id TEXT NOT NULL,
            question TEXT NOT NULL,
            options_json TEXT NOT NULL,
            answer_index INTEGER NOT NULL,
            explanation TEXT NOT NULL,
            position INTEGER NOT NULL,
            FOREIGN KEY(set_id) REFERENCES quiz_sets(id) ON DELETE CASCADE
          )
        ''');
        await _createDictionaryTables(db);
        await _createAppSettings(db);
        await _createXp(db);
        await _createQuizAttempts(db);
        await _createKanaProgress(db);
        await _createPathTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'ALTER TABLE messages ADD COLUMN activity_set_id TEXT',
          );
          await db.execute(
            'ALTER TABLE messages ADD COLUMN activity_link_label TEXT',
          );
          await _createDictionaryTables(db);
        }
        if (oldVersion < 3) await _createAppSettings(db);
        if (oldVersion < 4) await _createQuizAttempts(db);
        if (oldVersion < 5) {
          await db.execute(
            'ALTER TABLE messages ADD COLUMN attachments_json TEXT',
          );
        }
        if (oldVersion < 6) {
          // Existing cards become new cards: they are due immediately and
          // start scheduling from the next review.
          await db.execute('ALTER TABLE flashcards ADD COLUMN due_at INTEGER');
          await db.execute(
            'ALTER TABLE flashcards ADD COLUMN interval_days REAL NOT NULL DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE flashcards ADD COLUMN ease REAL NOT NULL DEFAULT 2.5',
          );
          await db.execute(
            'ALTER TABLE flashcards ADD COLUMN reps INTEGER NOT NULL DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE flashcards ADD COLUMN lapses INTEGER NOT NULL DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE flashcards ADD COLUMN reviewed_at INTEGER',
          );
          await db.execute('CREATE INDEX flashcards_due ON flashcards(due_at)');
        }
        if (oldVersion < 7) {
          await db.execute('ALTER TABLE conversations ADD COLUMN summary TEXT');
          await db.execute(
            'ALTER TABLE messages ADD COLUMN is_compaction_marker INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 8) {
          await _createKanaProgress(db);
        }
        if (oldVersion < 9) {
          await _createPathTables(db);
        }
        if (oldVersion < 10) {
          await _upgradePathTablesV10(db, pathTablesFresh: oldVersion < 9);
        }
        if (oldVersion < 12) await _createXp(db);
        if (oldVersion < 11) {
          // The path word a card belongs to; both then share one schedule.
          await db.execute('ALTER TABLE flashcards ADD COLUMN word_id TEXT');
          await db.execute(
            'CREATE INDEX flashcards_word ON flashcards(word_id)',
          );
        }
      },
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        await db.execute('PRAGMA journal_mode = WAL');
        await db.execute('PRAGMA synchronous = NORMAL');
      },
    );
  }

  static int _idCounter = 0;

  /// Unique even when called several times within the same microsecond.
  String _id() => '${DateTime.now().microsecondsSinceEpoch}-${_idCounter++}';

  static Future<void> _createQuizAttempts(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE quiz_attempts (
        id TEXT PRIMARY KEY,
        set_id TEXT NOT NULL,
        score INTEGER NOT NULL,
        total INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        FOREIGN KEY(set_id) REFERENCES quiz_sets(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX quiz_attempts_set ON quiz_attempts(set_id, created_at)',
    );
  }

  static Future<void> _createAppSettings(DatabaseExecutor db) async {
    await db.execute(
      'CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    );
    await db.execute('CREATE TABLE learning_days (day TEXT PRIMARY KEY)');
  }

  static Future<void> _createXp(DatabaseExecutor db) => db.execute(
    'CREATE TABLE xp_days (day TEXT PRIMARY KEY, xp INTEGER NOT NULL)',
  );

  Future<String?> getSetting(String key) async {
    final rows = await _settingsFor(key).query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  /// Reads several settings in one query. Startup needs five values; five
  /// round trips through the platform channel added up to a visible delay.
  Future<Map<String, String>> getSettings(Iterable<String> keys) async {
    final byDatabase = <Database, List<String>>{};
    for (final key in keys) {
      (byDatabase[_settingsFor(key)] ??= []).add(key);
    }
    final settings = <String, String>{};
    for (final MapEntry(key: database, value: list) in byDatabase.entries) {
      final rows = await database.query(
        'app_settings',
        columns: ['key', 'value'],
        where: 'key IN (${List.filled(list.length, '?').join(',')})',
        whereArgs: list,
      );
      for (final row in rows) {
        settings['${row['key']}'] = '${row['value']}';
      }
    }
    return settings;
  }

  Future<void> setSetting(String key, String value) async {
    await _settingsFor(key).insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<LearnerProfileNotes> loadLearnerProfile() async {
    final settings = await getSettings(const [
      'learner_goal',
      'learner_level',
      'learner_grammar_focus',
      'learner_recurring_mistakes',
    ]);
    return LearnerProfileNotes.fromMap(settings);
  }

  Future<void> saveLearnerProfile(LearnerProfileNotes profile) async {
    await setSetting('learner_goal', profile.targetGoal);
    await setSetting('learner_level', profile.currentLevel);
    await setSetting('learner_grammar_focus', profile.grammarFocus);
    await setSetting('learner_recurring_mistakes', profile.recurringMistakes);
  }

  Future<LearnerVocabularySnapshot> getVocabularySnapshot({
    int sampleLimit = 10,
    DateTime? now,
  }) async {
    final referenceTime = now ?? DateTime.now();
    final nowMillis = referenceTime.millisecondsSinceEpoch;
    final rows = await _db.query(
      'flashcards',
      columns: [
        'front',
        'known',
        'due_at',
        'interval_days',
        'ease',
        'reps',
        'lapses',
        'reviewed_at',
      ],
    );

    var totalCount = 0;
    var masteredCount = 0;
    var learningCount = 0;
    var dueCount = 0;

    final masteredCandidates = <String>[];
    final strugglingOrDueCandidates = <({String word, int priority})>[];

    for (final row in rows) {
      final rawFront = (row['front'] as String? ?? '').trim();
      if (rawFront.isEmpty) continue;
      totalCount++;
      final word = rawFront.length > 24
          ? '${rawFront.substring(0, 24)}…'
          : rawFront;

      final intervalDays = (row['interval_days'] as num?)?.toDouble() ?? 0.0;
      final ease = (row['ease'] as num?)?.toDouble() ?? 2.5;
      final reps = (row['reps'] as int?) ?? 0;
      final lapses = (row['lapses'] as int?) ?? 0;
      final reviewedAt = row['reviewed_at'] as int?;
      final dueAt = row['due_at'] as int?;
      final knownFlag = ((row['known'] as int?) ?? 0) == 1;

      final isMastered = intervalDays >= 14.0 && lapses == 0;
      final isLearning =
          !isMastered &&
          (reps > 0 || reviewedAt != null || intervalDays > 0 || knownFlag);
      // Matches getDueFlashcards/dueFlashcardCount: new cards without a due
      // date count as due too.
      final isDue = dueAt == null || dueAt <= nowMillis;

      if (isMastered) {
        masteredCount++;
        if (masteredCandidates.length < sampleLimit &&
            !masteredCandidates.contains(word)) {
          masteredCandidates.add(word);
        }
      } else if (isLearning) {
        learningCount++;
      }

      if (isDue) {
        dueCount++;
      }

      if (!isMastered && (isDue || isLearning)) {
        final priority =
            lapses * 100 +
            (dueAt != null && dueAt <= nowMillis ? 50 : 0) +
            ((3.0 - ease).clamp(0.0, 2.0) * 20).round();
        strugglingOrDueCandidates.add((word: word, priority: priority));
      }
    }

    strugglingOrDueCandidates.sort((a, b) => b.priority.compareTo(a.priority));

    final learningOrDueSamples = <String>[];
    for (final entry in strugglingOrDueCandidates) {
      if (learningOrDueSamples.length >= sampleLimit) break;
      if (!learningOrDueSamples.contains(entry.word)) {
        learningOrDueSamples.add(entry.word);
      }
    }

    return LearnerVocabularySnapshot(
      totalCount: totalCount,
      masteredCount: masteredCount,
      learningCount: learningCount,
      dueCount: dueCount,
      masteredSamples: masteredCandidates,
      learningOrDueSamples: learningOrDueSamples,
    );
  }

  Future<void> recordLearningActivity([DateTime? at]) async {
    final day = streakDayKey(at ?? DateTime.now());
    await _db.insert('learning_days', {
      'day': day,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  /// Every stored learning day as a `yyyy-MM-dd` key.
  Future<Set<String>> learningDayKeys() async {
    final rows = await _db.query('learning_days', columns: ['day']);
    return rows.map((row) => '${row['day']}').toSet();
  }

  Future<void> addXp(int xp, [DateTime? at]) => _db.rawInsert(
    'INSERT INTO xp_days (day, xp) VALUES (?, ?) '
    'ON CONFLICT(day) DO UPDATE SET xp = xp + excluded.xp',
    [streakDayKey(at ?? DateTime.now()), xp],
  );

  /// XP by `yyyy-MM-dd` key.
  Future<Map<String, int>> xpDays() async => {
    for (final row in await _db.query('xp_days'))
      '${row['day']}': row['xp'] as int,
  };

  Future<int> currentStreak([DateTime? at]) async {
    final keys = await learningDayKeys();
    return computeStreakStats(keys, at ?? DateTime.now()).current;
  }

  static Future<void> _createDictionaryTables(DatabaseExecutor db) async {
    await db.execute(
      'CREATE TABLE dictionary_entries (id TEXT PRIMARY KEY, kanji_json TEXT NOT NULL, readings_json TEXT NOT NULL, senses_json TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE dictionary_terms (term TEXT NOT NULL, entry_id TEXT NOT NULL, PRIMARY KEY(term, entry_id), FOREIGN KEY(entry_id) REFERENCES dictionary_entries(id) ON DELETE CASCADE)',
    );
    await db.execute(
      'CREATE INDEX dictionary_term_lookup ON dictionary_terms(term)',
    );
    await db.execute(
      'CREATE TABLE dictionary_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    );
  }

  Future<bool> hasDictionaryData() async {
    final rows = await _db.rawQuery(
      'SELECT value FROM dictionary_meta WHERE key = ?',
      ['entry_count'],
    );
    return rows.isNotEmpty &&
        (int.tryParse(rows.first['value'] as String) ?? 0) > 0;
  }

  Future<int?> getDictionaryUpdatedAt() async {
    final rows = await _db.query(
      'dictionary_meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['updated_at'],
    );
    return rows.isEmpty ? null : int.tryParse(rows.first['value'] as String);
  }

  Future<void> beginDictionaryImport() async {
    await _db.execute('DROP TABLE IF EXISTS dictionary_terms_stage');
    await _db.execute('DROP TABLE IF EXISTS dictionary_entries_stage');
    await _db.execute(
      'CREATE TABLE dictionary_entries_stage (id TEXT PRIMARY KEY, kanji_json TEXT NOT NULL, readings_json TEXT NOT NULL, senses_json TEXT NOT NULL)',
    );
    await _db.execute(
      'CREATE TABLE dictionary_terms_stage (term TEXT NOT NULL, entry_id TEXT NOT NULL, PRIMARY KEY(term, entry_id))',
    );
  }

  Future<void> addDictionaryBatch(List<Map<String, Object?>> entries) async {
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final entry in entries) {
        final id = entry['id'] as String;
        batch.insert('dictionary_entries_stage', {
          'id': id,
          'kanji_json': jsonEncode(entry['kanji']),
          'readings_json': jsonEncode(entry['readings']),
          'senses_json': jsonEncode(entry['senses']),
        });
        final terms = (entry['terms'] as Iterable).cast<String>().toSet();
        for (final term in terms) {
          if (term.trim().isEmpty) continue;
          batch.insert('dictionary_terms_stage', {
            'term': term,
            'entry_id': id,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> finishDictionaryImport(int entryCount) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      await txn.execute('DROP TABLE dictionary_terms');
      await txn.execute('DROP TABLE dictionary_entries');
      await txn.execute(
        'ALTER TABLE dictionary_entries_stage RENAME TO dictionary_entries',
      );
      await txn.execute(
        'ALTER TABLE dictionary_terms_stage RENAME TO dictionary_terms',
      );
      await txn.execute(
        'CREATE INDEX dictionary_term_lookup ON dictionary_terms(term)',
      );
      await txn.insert('dictionary_meta', {
        'key': 'updated_at',
        'value': '$now',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert('dictionary_meta', {
        'key': 'entry_count',
        'value': '$entryCount',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> cancelDictionaryImport() async {
    await _db.execute('DROP TABLE IF EXISTS dictionary_terms_stage');
    await _db.execute('DROP TABLE IF EXISTS dictionary_entries_stage');
  }

  /// Smallest string greater than every string that starts with [prefix].
  static String _prefixEnd(String prefix) {
    final runes = prefix.runes.toList();
    var last = runes.removeLast() + 1;
    if (last >= 0xD800 && last <= 0xDFFF) last = 0xE000;
    return String.fromCharCodes([...runes, last]);
  }

  /// Reads an answer index leniently: small models answer with 1, "1" or "B".
  static int _answerIndex(Object? value, int optionCount) {
    int? index;
    if (value is num) {
      index = value.toInt();
    } else if (value is String) {
      final text = value.trim();
      index = int.tryParse(text);
      if (index == null && text.length == 1) {
        final letter = text.toUpperCase().codeUnitAt(0) - 65; // A=0
        if (letter >= 0 && letter < optionCount) index = letter;
      }
    }
    return index ?? -1;
  }

  Future<List<Map<String, Object?>>> searchDictionary(
    String query, {
    int limit = 10,
  }) async {
    // Romaji, kana width and common conjugations are expanded into candidate
    // dictionary forms before the indexed prefix scan runs.
    final variants = dictionarySearchVariants(query);
    if (variants.isEmpty) return const [];

    final rowsById = <String, Map<String, Object?>>{};
    final rankById = <String, int>{};
    for (var index = 0; index < variants.length; index++) {
      final variant = variants[index];
      // Terms are stored lower-case, so a binary range scan gives a prefix
      // match that uses the term index and needs no LIKE escaping.
      final rows = await _db.rawQuery(
        '''
        SELECT e.id, e.kanji_json, e.readings_json, e.senses_json, MIN(CASE WHEN t.term = ? THEN 0 ELSE 1 END) AS exact_match
        FROM dictionary_terms t JOIN dictionary_entries e ON e.id = t.entry_id
        WHERE t.term >= ? AND t.term < ?
        GROUP BY e.id ORDER BY exact_match ASC, e.id ASC LIMIT ?
      ''',
        [variant, variant, _prefixEnd(variant), limit],
      );
      for (final row in rows) {
        final id = row['id'] as String;
        final exact = (row['exact_match'] as num?)?.toInt() ?? 1;
        final rank = exact * 100 + index;
        final previous = rankById[id];
        if (previous == null || rank < previous) {
          rankById[id] = rank;
          rowsById[id] = row;
        }
      }
    }

    final ordered = rowsById.keys.toList()
      ..sort((a, b) => rankById[a]!.compareTo(rankById[b]!));
    return ordered
        .take(limit)
        .map((id) {
          final row = rowsById[id]!;
          return {
            ...row,
            'kanji': jsonDecode(row['kanji_json'] as String) as List<dynamic>,
            'readings':
                jsonDecode(row['readings_json'] as String) as List<dynamic>,
            'senses': jsonDecode(row['senses_json'] as String) as List<dynamic>,
          };
        })
        .toList(growable: false);
  }

  /// The dictionary words that make up [text], found by always taking the
  /// longest known word first. Lone kana are particles and are skipped.
  Future<List<Map<String, Object?>>> lookupWords(String text) async {
    final runes = text.runes.take(60).map(String.fromCharCode).toList();
    final found = <String, Map<String, Object?>>{};
    var start = 0;
    while (start < runes.length) {
      var step = 1;
      for (var length = math.min(12, runes.length - start); length > 0; length--) {
        final part = runes.sublist(start, start + length).join();
        if (length == 1 && RegExp(r'[\u3040-\u30ff]').hasMatch(part)) continue;
        final variants = dictionarySearchVariants(part);
        if (variants.isEmpty) continue;
        final rows = await _db.rawQuery(
          '''
          SELECT e.id, e.kanji_json, e.readings_json, e.senses_json
          FROM dictionary_terms t JOIN dictionary_entries e ON e.id = t.entry_id
          WHERE t.term IN (${List.filled(variants.length, '?').join(',')})
          GROUP BY e.id ORDER BY MIN(t.term != ?), e.id LIMIT 2
          ''',
          [...variants, variants.first],
        );
        if (rows.isEmpty) continue;
        for (final row in rows) {
          found['${row['id']}'] = {
            ...row,
            'kanji': jsonDecode(row['kanji_json'] as String),
            'readings': jsonDecode(row['readings_json'] as String),
            'senses': jsonDecode(row['senses_json'] as String),
          };
        }
        step = length;
        break;
      }
      start += step;
    }
    return found.values.toList();
  }

  /// All readings of the dictionary entries written as [word].
  Future<List<String>> readingsOf(String word) async {
    final rows = await _db.rawQuery(
      '''
      SELECT e.kanji_json, e.readings_json
      FROM dictionary_terms t JOIN dictionary_entries e ON e.id = t.entry_id
      WHERE t.term = ? GROUP BY e.id ORDER BY e.id
      ''',
      [word],
    );
    return [
      for (final row in rows)
        if ((jsonDecode(row['kanji_json'] as String) as List).contains(word))
          ...(jsonDecode(row['readings_json'] as String) as List).cast<String>(),
    ];
  }

  Future<void> createConversation(
    String id, {
    String title = 'New Chat',
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.insert('conversations', {
      'id': id,
      'title': title,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateConversationTitle(String id, String title) async {
    await _db.update(
      'conversations',
      {'title': title, 'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> touchConversation(String id) => _db.update(
    'conversations',
    {'updated_at': DateTime.now().millisecondsSinceEpoch},
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<void> saveMessage({
    required String conversationId,
    required String role,
    required String content,
    String? toolName,
    String? activitySetId,
    String? activityLinkLabel,
    List<ChatAttachment> attachments = const [],
    bool isCompactionMarker = false,
  }) async {
    await _db.insert('messages', {
      'id': _id(),
      'conversation_id': conversationId,
      'role': role,
      'content': content,
      'tool_name': toolName,
      'activity_set_id': activitySetId,
      'activity_link_label': activityLinkLabel,
      'attachments_json': ChatAttachment.encodeList(attachments),
      'is_compaction_marker': isCompactionMarker ? 1 : 0,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
    await touchConversation(conversationId);
  }

  Future<void> updateConversationSummary(
    String conversationId,
    String summary,
  ) async {
    await _db.update(
      'conversations',
      {
        'summary': summary.trim(),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [conversationId],
    );
  }

  Future<String?> getConversationSummary(String conversationId) async {
    final rows = await _db.query(
      'conversations',
      columns: ['summary'],
      where: 'id = ?',
      whereArgs: [conversationId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['summary'] as String?;
  }

  Future<List<Map<String, Object?>>> getConversations() =>
      _db.query('conversations', orderBy: 'updated_at DESC');

  Future<List<Map<String, Object?>>> getMessages(String conversationId) =>
      _db.query(
        'messages',
        where: 'conversation_id = ?',
        whereArgs: [conversationId],
        orderBy: 'created_at ASC',
      );

  /// Case-insensitive title search for the chat history sheet.
  Future<List<Map<String, Object?>>> searchConversations(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return getConversations();
    final escaped = trimmed
        .replaceAll('\\', '\\\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
    final pattern = '%$escaped%';
    // Match the title or anything said in the conversation, so searching for
    // a word from an answer still finds the chat.
    return _db.rawQuery(
      "SELECT * FROM conversations "
      "WHERE title LIKE ? ESCAPE '\\' "
      "OR EXISTS ("
      "SELECT 1 FROM messages "
      "WHERE messages.conversation_id = conversations.id "
      "AND messages.content LIKE ? ESCAPE '\\'"
      ") "
      "ORDER BY updated_at DESC",
      [pattern, pattern],
    );
  }

  /// Removes a chat, its messages and their pictures. Flashcard and quiz sets
  /// stay available; their `conversation_id` is cleared by the schema.
  Future<void> deleteConversation(String id) async {
    Set<String> picturesIn(List<Map<String, Object?>> rows) => {
      for (final row in rows)
        for (final picture in ChatAttachment.listFromJson(
          row['attachments_json'],
        ))
          picture.path,
    };
    final folder = await _attachmentFolder();
    final gone = picturesIn(
      await _db.query(
        'messages',
        columns: ['attachments_json'],
        where: 'conversation_id = ? AND attachments_json IS NOT NULL',
        whereArgs: [id],
      ),
    );
    await _db.transaction((txn) async {
      await txn.delete(
        'messages',
        where: 'conversation_id = ?',
        whereArgs: [id],
      );
      await txn.delete('conversations', where: 'id = ?', whereArgs: [id]);
    });
    if (gone.isEmpty) return;
    final kept = picturesIn(
      await _db.query(
        'messages',
        columns: ['attachments_json'],
        where: 'attachments_json IS NOT NULL',
      ),
    );
    for (final path in gone.difference(kept)) {
      if (!p.equals(p.dirname(path), folder)) continue;
      try {
        await File(path).delete();
      } on FileSystemException {
        // Already gone.
      }
    }
  }

  Future<void> resetPathMode() async {
    await _db.transaction((txn) async {
      await txn.delete('path_sessions');
      await txn.delete('path_jobs');
      await txn.delete('path_word_stats');
      await txn.delete('path_lesson_attempts');
      await txn.delete('path_lessons');
    });
    await setSetting('path_start_unit', '');
    await setSetting('path_interests', '');
    await setSetting('path_notes', '');
    await setSetting('path_placement_done', '0');
    await setSetting('path_unit_order', '');
    await setSetting('path_order_for', '');
    await setSetting('path_goal', '');
  }

  Future<String> saveFlashcardSet({
    required String? conversationId,
    required String title,
    required List<Map<String, dynamic>> cards,
  }) async {
    final validCards = cards
        .where(
          (card) =>
              '${card['front'] ?? card['question'] ?? ''}'.trim().isNotEmpty &&
              '${card['back'] ?? card['answer'] ?? ''}'.trim().isNotEmpty,
        )
        .toList();
    if (validCards.isEmpty) {
      throw const FormatException(
        'The generated set did not contain valid flashcards.',
      );
    }
    final setId = _id();
    await _db.transaction((txn) async {
      await txn.insert('flashcard_sets', {
        'id': setId,
        'conversation_id': conversationId,
        'title': title,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
      for (var i = 0; i < validCards.length; i++) {
        final card = validCards[i];
        final front = '${card['front'] ?? card['question'] ?? ''}'.trim();
        final back = '${card['back'] ?? card['answer'] ?? ''}'.trim();
        if (front.isEmpty || back.isEmpty) continue;
        await txn.insert('flashcards', {
          'id': _id(),
          'set_id': setId,
          'front': front,
          'back': back,
          'position': i,
        });
      }
    });
    return setId;
  }

  /// Creates an empty deck. Used by "Add to deck" in the dictionary, where the
  /// first card arrives right after the deck itself.
  Future<String> createFlashcardDeck({
    required String title,
    String? conversationId,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('A deck needs a name.');
    }
    final setId = _id();
    await _db.insert('flashcard_sets', {
      'id': setId,
      'conversation_id': conversationId,
      'title': trimmed,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
    return setId;
  }

  /// Adds one card at the end of [setId].
  ///
  /// Returns `false` when the front side is already in the deck, so tapping
  /// "Add to deck" twice is harmless. New cards have no due date and therefore
  /// show up as due in the spaced-repetition queue immediately.
  Future<bool> addFlashcardToSet({
    required String setId,
    required String front,
    required String back,
  }) async {
    final trimmedFront = front.trim();
    final trimmedBack = back.trim();
    if (trimmedFront.isEmpty || trimmedBack.isEmpty) return false;
    final existing = await _db.query(
      'flashcards',
      columns: ['id'],
      where: 'set_id = ? AND front = ?',
      whereArgs: [setId, trimmedFront],
      limit: 1,
    );
    if (existing.isNotEmpty) return false;
    final next = await _db.rawQuery(
      'SELECT COALESCE(MAX(position), -1) + 1 AS next FROM flashcards WHERE set_id = ?',
      [setId],
    );
    await _db.insert('flashcards', {
      'id': _id(),
      'set_id': setId,
      'front': trimmedFront,
      'back': trimmedBack,
      'position': (next.first['next'] as num?)?.toInt() ?? 0,
    });
    return true;
  }

  Future<List<Map<String, Object?>>> getFlashcardSets() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return _db.rawQuery(
      '''
      SELECT s.*, COUNT(c.id) AS card_count,
             COALESCE(SUM(CASE WHEN c.known = 1 THEN 1 ELSE 0 END), 0) AS known_count,
             COALESCE(SUM(CASE WHEN c.id IS NOT NULL AND (c.due_at IS NULL OR c.due_at <= ?) THEN 1 ELSE 0 END), 0) AS due_count
      FROM flashcard_sets s LEFT JOIN flashcards c ON c.set_id = s.id
      GROUP BY s.id ORDER BY s.created_at DESC
      ''',
      [now],
    );
  }

  /// Cards that are new or whose review date has passed.
  Future<List<Map<String, Object?>>> getDueFlashcards({
    String? setId,
    int limit = 60,
    DateTime? at,
  }) {
    final now = (at ?? DateTime.now()).millisecondsSinceEpoch;
    final due = 'due_at IS NULL OR due_at <= ?';
    if (setId == null) {
      return _db.query(
        'flashcards',
        where: due,
        whereArgs: [now],
        orderBy: 'COALESCE(due_at, 0) ASC, position ASC',
        limit: limit,
      );
    }
    return _db.query(
      'flashcards',
      where: 'set_id = ? AND ($due)',
      whereArgs: [setId, now],
      orderBy: 'COALESCE(due_at, 0) ASC, position ASC',
      limit: limit,
    );
  }

  Future<int> dueFlashcardCount({DateTime? at}) async {
    final now = (at ?? DateTime.now()).millisecondsSinceEpoch;
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS due FROM flashcards WHERE due_at IS NULL OR due_at <= ?',
      [now],
    );
    return (rows.first['due'] as num?)?.toInt() ?? 0;
  }

  /// Applies a spaced-repetition rating and stores the new schedule.
  Future<ReviewSchedule> reviewFlashcard(
    String id,
    ReviewRating rating, {
    DateTime? at,
  }) async {
    final rows = await _db.query(
      'flashcards',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('Unknown flashcard: $id');
    }
    final row = rows.first;
    final now = at ?? DateTime.now();
    final schedule = scheduleReview(
      rating: rating,
      reps: (row['reps'] as num?)?.toInt() ?? 0,
      intervalDays: (row['interval_days'] as num?)?.toDouble() ?? 0,
      ease: (row['ease'] as num?)?.toDouble() ?? 2.5,
      lapses: (row['lapses'] as num?)?.toInt() ?? 0,
      now: now,
    );
    final values = {
      'due_at': schedule.dueAt.millisecondsSinceEpoch,
      'interval_days': schedule.intervalDays,
      'ease': schedule.ease,
      'reps': schedule.reps,
      'lapses': schedule.lapses,
    };
    final card = {
      ...values,
      'known': schedule.known ? 1 : 0,
      'reviewed_at': now.millisecondsSinceEpoch,
    };
    await _db.update('flashcards', card, where: 'id = ?', whereArgs: [id]);
    final wordId = row['word_id'] as String?;
    if (wordId != null) {
      await _db.update(
        'flashcards',
        card,
        where: 'word_id = ?',
        whereArgs: [wordId],
      );
      await _db.update(
        'path_word_stats',
        {...values, 'last_seen_at': now.millisecondsSinceEpoch},
        where: 'word_id = ?',
        whereArgs: [wordId],
      );
    }
    return schedule;
  }

  /// A card with a new front is no longer the path word it came from.
  Future<void> updateFlashcard(
    String id, {
    required String front,
    required String back,
  }) => _db.rawUpdate(
    'UPDATE flashcards SET word_id = CASE WHEN front = ? THEN word_id END, '
    'front = ?, back = ? WHERE id = ?',
    [front, front, back, id],
  );

  Future<void> deleteFlashcard(String id) =>
      _db.delete('flashcards', where: 'id = ?', whereArgs: [id]);

  /// Marks every card of a set as not yet known and clears its schedule.
  Future<void> resetFlashcardProgress(String setId) => _db.update(
    'flashcards',
    {
      'known': 0,
      'due_at': null,
      'interval_days': 0,
      'ease': 2.5,
      'reps': 0,
      'lapses': 0,
      'reviewed_at': null,
    },
    where: 'set_id = ?',
    whereArgs: [setId],
  );

  /// Deletes a set together with its cards.
  Future<void> deleteFlashcardSet(String setId) async {
    await _db.delete('flashcards', where: 'set_id = ?', whereArgs: [setId]);
    await _db.delete('flashcard_sets', where: 'id = ?', whereArgs: [setId]);
  }

  Future<List<Map<String, Object?>>> getFlashcards(String setId) => _db.query(
    'flashcards',
    where: 'set_id = ?',
    whereArgs: [setId],
    orderBy: 'position ASC',
  );

  /// Practice mode's binary "know it / practice" still feeds the scheduler:
  /// knowing a card is a *Good* review, missing it is *Again*.
  Future<void> markFlashcard(String id, {required bool known}) =>
      reviewFlashcard(id, known ? ReviewRating.good : ReviewRating.again);

  /// Rates a card for [xp] points and returns what takes all of it back: the
  /// card, the same word in other sets, its progress on the path and the points.
  Future<Future<void> Function()> reviewFlashcardWithUndo(
    String id,
    ReviewRating rating, {
    required int xp,
  }) async {
    final card = await _db.query('flashcards', where: 'id = ?', whereArgs: [id]);
    final wordId = card.firstOrNull?['word_id'] as String?;
    final cards = wordId == null
        ? card
        : await _db.query(
            'flashcards',
            where: 'word_id = ?',
            whereArgs: [wordId],
          );
    final words = wordId == null
        ? const <Map<String, Object?>>[]
        : await _db.query(
            'path_word_stats',
            where: 'word_id = ?',
            whereArgs: [wordId],
          );
    await reviewFlashcard(id, rating);
    final day = DateTime.now();
    await addXp(xp, day);
    return () => _db.transaction((txn) async {
      const schedule = ['due_at', 'interval_days', 'ease', 'reps', 'lapses'];
      for (final row in cards) {
        await txn.update(
          'flashcards',
          {
            for (final key in [...schedule, 'known', 'reviewed_at'])
              key: row[key],
          },
          where: 'id = ?',
          whereArgs: [row['id']],
        );
      }
      for (final row in words) {
        await txn.update(
          'path_word_stats',
          {
            for (final key in [...schedule, 'last_seen_at']) key: row[key],
          },
          where: 'word_id = ?',
          whereArgs: [wordId],
        );
      }
      await txn.rawUpdate(
        'UPDATE xp_days SET xp = MAX(0, xp - ?) WHERE day = ?',
        [xp, streakDayKey(day)],
      );
    });
  }

  Future<String> saveQuizSet({
    required String? conversationId,
    required String title,
    required List<Map<String, dynamic>> questions,
  }) async {
    final validQuestions = questions.where((question) {
      final rawOptions = question['options'];
      final optionCount = rawOptions is List ? rawOptions.length : 0;
      final answerIndex = _answerIndex(question['answerIndex'], optionCount);
      return '${question['question'] ?? ''}'.trim().isNotEmpty &&
          optionCount >= 2 &&
          answerIndex >= 0 &&
          answerIndex < optionCount;
    }).toList();
    if (validQuestions.isEmpty) {
      throw const FormatException(
        'The generated quiz did not contain valid questions.',
      );
    }
    final setId = _id();
    await _db.transaction((txn) async {
      await txn.insert('quiz_sets', {
        'id': setId,
        'conversation_id': conversationId,
        'title': title,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
      for (var i = 0; i < validQuestions.length; i++) {
        final question = validQuestions[i];
        final prompt = '${question['question'] ?? ''}'.trim();
        final options = (question['options'] as List<dynamic>)
            .map((e) => '$e')
            .toList();
        if (prompt.isEmpty || options.length < 2) continue;
        await txn.insert('quiz_questions', {
          'id': _id(),
          'set_id': setId,
          'question': prompt,
          'options_json': jsonEncode(options),
          'answer_index': _answerIndex(question['answerIndex'], options.length),
          'explanation': '${question['explanation'] ?? ''}',
          'position': i,
        });
      }
    });
    return setId;
  }

  Future<List<Map<String, Object?>>> getQuizSets() => _db.rawQuery('''
    SELECT s.*, COUNT(q.id) AS question_count,
      (SELECT COUNT(*) FROM quiz_attempts a WHERE a.set_id = s.id) AS attempt_count,
      (SELECT MAX(a.score * 1.0 / a.total) FROM quiz_attempts a WHERE a.set_id = s.id AND a.total > 0) AS best_ratio,
      (SELECT a.score * 1.0 / a.total FROM quiz_attempts a WHERE a.set_id = s.id AND a.total > 0 ORDER BY a.created_at DESC LIMIT 1) AS last_ratio
    FROM quiz_sets s LEFT JOIN quiz_questions q ON q.set_id = s.id
    GROUP BY s.id ORDER BY s.created_at DESC
  ''');

  /// Stores the result of one finished run through a quiz.
  Future<void> saveQuizAttempt({
    required String setId,
    required int score,
    required int total,
  }) async {
    if (total <= 0) return;
    await _db.insert('quiz_attempts', {
      'id': _id(),
      'set_id': setId,
      'score': score,
      'total': total,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// Forgets all stored results of a quiz (the questions stay).
  Future<void> resetQuizResults(String setId) =>
      _db.delete('quiz_attempts', where: 'set_id = ?', whereArgs: [setId]);

  /// Deletes a quiz together with its questions and results.
  Future<void> deleteQuizSet(String setId) async {
    await _db.delete('quiz_attempts', where: 'set_id = ?', whereArgs: [setId]);
    await _db.delete('quiz_questions', where: 'set_id = ?', whereArgs: [setId]);
    await _db.delete('quiz_sets', where: 'id = ?', whereArgs: [setId]);
  }

  Future<List<Map<String, Object?>>> getQuizQuestions(String setId) async {
    final rows = await _db.query(
      'quiz_questions',
      where: 'set_id = ?',
      whereArgs: [setId],
      orderBy: 'position ASC',
    );
    return rows
        .map(
          (row) => {
            ...row,
            'options':
                (jsonDecode(row['options_json'] as String) as List<dynamic>),
          },
        )
        .toList();
  }

  /// Everything the learner made, as one backup, and the attached pictures.
  Future<(Backup, List<File>)> createBackup() async {
    final pictures = <String>{};
    final folder = await _attachmentFolder();
    Future<Map<String, List<Map<String, Object?>>>> read(Database db) async {
      final tables = <String, List<Map<String, Object?>>>{};
      await db.transaction((txn) async {
        for (final name in Backup.tableNames) {
          tables[name] = await txn.query(name);
        }
      });
      tables['app_settings'] = [
        for (final row in tables['app_settings']!)
          if (!Backup.deviceSettings.contains(row['key'])) row,
      ];
      for (final row in tables['messages']!) {
        for (final picture in ChatAttachment.listFromJson(
          row['attachments_json'],
        )) {
          if (p.equals(p.dirname(picture.path), folder)) {
            pictures.add(picture.path);
          }
        }
      }
      return tables;
    }

    final tables = await read(_main);
    final languages = <String, Map<String, List<Map<String, Object?>>>>{};
    for (final language in LearningLanguage.values) {
      if (language.isJapanese) continue;
      await _withLanguage(
        language,
        create: false,
        (db) async => languages[language.code] = await read(db),
      );
    }
    return (
      Backup(
        schema: _schemaVersion,
        createdAt: DateTime.now(),
        tables: tables,
        languages: languages,
      ),
      [for (final path in pictures) File(path)],
    );
  }

  /// Runs [action] on the database of another language than Japanese. Without
  /// [create] a language never used is skipped.
  Future<void> _withLanguage(
    LearningLanguage language,
    Future<void> Function(Database db) action, {
    required bool create,
  }) async {
    if (language == LearningLanguage.current) return action(_db);
    final file = _fileFor(language);
    if (!create &&
        !await databaseExists(p.join(await getDatabasesPath(), file))) {
      return;
    }
    final db = await _openFile(file);
    try {
      await action(db);
    } finally {
      await db.close();
    }
  }

  /// Replaces the learner's data with [backup]. All rows of a language or none:
  /// a broken backup leaves that database as it was. A language the backup does
  /// not know keeps its data.
  Future<void> restoreBackup(
    Backup backup, {
    Stream<(String, List<int>)> pictures = const Stream.empty(),
  }) async {
    final folder = await _attachmentFolder();
    await Directory(folder).create(recursive: true);
    for (final MapEntry(:key, :value) in backup.files.entries) {
      await File(p.join(folder, key)).writeAsBytes(base64Decode(value));
    }
    await for (final (name, bytes) in pictures) {
      await File(p.join(folder, name)).writeAsBytes(bytes);
    }
    await _restoreTables(_main, backup.tables, folder);
    for (final language in LearningLanguage.values) {
      final tables = backup.languages[language.code];
      if (language.isJapanese || tables == null) continue;
      await _withLanguage(
        language,
        create: true,
        (db) => _restoreTables(db, tables, folder),
      );
    }
  }

  static Future<void> _restoreTables(
    Database db,
    Map<String, List<Map<String, Object?>>> tables,
    String folder,
  ) async {
    await db.transaction((txn) async {
      final kept = await txn.query(
        'app_settings',
        where: 'key IN (${Backup.deviceSettings.map((_) => '?').join(',')})',
        whereArgs: Backup.deviceSettings.toList(),
      );
      // Rows of unfinished AI jobs would refer to the old lessons.
      await txn.delete('path_jobs');
      for (final name in Backup.tableNames.reversed) {
        await txn.delete(name);
      }
      for (final name in Backup.tableNames) {
        final columns = {
          for (final column in await txn.rawQuery('PRAGMA table_info($name)'))
            column['name'] as String,
        };
        final batch = txn.batch();
        for (final row in tables[name] ?? const []) {
          if (name == 'app_settings' &&
              Backup.deviceSettings.contains(row['key'])) {
            continue;
          }
          batch.insert(name, {
            for (final MapEntry(:key, :value) in row.entries)
              if (columns.contains(key))
                key: key == 'attachments_json'
                    ? _movedAttachments(value, folder)
                    : value,
          });
        }
        await batch.commit(noResult: true);
      }
      for (final row in kept) {
        await txn.insert('app_settings', row);
      }
    });
  }

  /// Where the app keeps attached pictures (`filesDir/attachments`).
  static Future<String> _attachmentFolder() async =>
      p.join(p.dirname(await getDatabasesPath()), 'files', 'attachments');

  static String? _movedAttachments(Object? json, String folder) =>
      ChatAttachment.encodeList([
        for (final picture in ChatAttachment.listFromJson(json))
          ChatAttachment(
            path: p.join(folder, p.basename(picture.path)),
            name: picture.name,
          ),
      ]);

  Future<void> close() async {
    // Drop the cached singleton so a later open() does not return this closed
    // database instance.
    _instance = null;
    if (_db != _main) await _db.close();
    await _main.close();
  }

  static Future<void> _createKanaProgress(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS kana_progress (
        char TEXT NOT NULL,
        mode TEXT NOT NULL,
        due_at INTEGER,
        interval_days REAL NOT NULL DEFAULT 0,
        ease REAL NOT NULL DEFAULT 2.5,
        reps INTEGER NOT NULL DEFAULT 0,
        lapses INTEGER NOT NULL DEFAULT 0,
        reviewed_at INTEGER,
        PRIMARY KEY (char, mode)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS kana_progress_due ON kana_progress(mode, due_at)',
    );
  }

  static Future<void> _createPathTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS path_lessons (
        id TEXT PRIMARY KEY,
        status TEXT NOT NULL DEFAULT 'ready',
        stars INTEGER NOT NULL DEFAULT 0,
        content_json TEXT,
        content_source TEXT NOT NULL DEFAULT 'static',
        generated_at INTEGER,
        flagged INTEGER NOT NULL DEFAULT 0,
        completed_at INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS path_word_stats (
        word_id TEXT PRIMARY KEY,
        seen INTEGER NOT NULL DEFAULT 0,
        wrong INTEGER NOT NULL DEFAULT 0,
        last_wrong_at INTEGER,
        correct_streak INTEGER NOT NULL DEFAULT 0,
        last_seen_at INTEGER,
        due_at INTEGER,
        interval_days REAL NOT NULL DEFAULT 0,
        ease REAL NOT NULL DEFAULT 2.5,
        reps INTEGER NOT NULL DEFAULT 0,
        lapses INTEGER NOT NULL DEFAULT 0,
        skills_json TEXT NOT NULL DEFAULT '{}'
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS path_jobs (
        lesson_id TEXT PRIMARY KEY,
        state TEXT NOT NULL,
        attempts INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL
      )
    ''');
    // One in-flight lesson session per lesson, so closing the app mid-lesson
    // resumes at the last finished exercise.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS path_sessions (
        lesson_id TEXT PRIMARY KEY,
        session_json TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await _createPathAttempts(db);
  }

  static Future<void> _createPathAttempts(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS path_lesson_attempts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        lesson_id TEXT NOT NULL,
        stars INTEGER NOT NULL DEFAULT 0,
        accuracy REAL NOT NULL DEFAULT 0,
        mistakes INTEGER NOT NULL DEFAULT 0,
        total_exercises INTEGER NOT NULL DEFAULT 0,
        duration_seconds INTEGER NOT NULL DEFAULT 0,
        completed_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS path_lesson_attempts_lesson '
      'ON path_lesson_attempts(lesson_id, completed_at)',
    );
  }

  static Future<void> _upgradePathTablesV10(
    DatabaseExecutor db, {
    required bool pathTablesFresh,
  }) async {
    if (!pathTablesFresh) {
      await db.execute(
        'ALTER TABLE path_word_stats ADD COLUMN correct_streak INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute(
        'ALTER TABLE path_word_stats ADD COLUMN last_seen_at INTEGER',
      );
      await db.execute('ALTER TABLE path_word_stats ADD COLUMN due_at INTEGER');
      await db.execute(
        'ALTER TABLE path_word_stats ADD COLUMN interval_days REAL NOT NULL DEFAULT 0',
      );
      await db.execute(
        'ALTER TABLE path_word_stats ADD COLUMN ease REAL NOT NULL DEFAULT 2.5',
      );
      await db.execute(
        'ALTER TABLE path_word_stats ADD COLUMN reps INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute(
        'ALTER TABLE path_word_stats ADD COLUMN lapses INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute(
        "ALTER TABLE path_word_stats ADD COLUMN skills_json TEXT NOT NULL DEFAULT '{}'",
      );
      // Existing words were never scheduled before v10. Treat them as due now
      // so they enter the adaptive review queue instead of disappearing.
      final now = DateTime.now().millisecondsSinceEpoch;
      await db.rawUpdate(
        '''
        UPDATE path_word_stats
        SET last_seen_at = COALESCE(last_wrong_at, ?),
            due_at = COALESCE(last_wrong_at, ?)
        WHERE seen > 0 AND due_at IS NULL
        ''',
        [now, now],
      );
    }
    await _createPathAttempts(db);
  }

  Future<Map<String, KanaProgress>> getKanaProgress({String? mode}) async {
    final rows = await _db.query(
      'kana_progress',
      where: mode != null ? 'mode = ?' : null,
      whereArgs: mode != null ? [mode] : null,
    );
    final map = <String, KanaProgress>{};
    for (final row in rows) {
      final char = row['char'] as String;
      final m = row['mode'] as String;
      final dueAt = row['due_at'] != null
          ? DateTime.fromMillisecondsSinceEpoch(row['due_at'] as int)
          : null;
      final reviewedAt = row['reviewed_at'] != null
          ? DateTime.fromMillisecondsSinceEpoch(row['reviewed_at'] as int)
          : null;
      map['$char-$m'] = KanaProgress(
        char: char,
        mode: m,
        dueAt: dueAt,
        intervalDays: (row['interval_days'] as num).toDouble(),
        ease: (row['ease'] as num).toDouble(),
        reps: row['reps'] as int,
        lapses: row['lapses'] as int,
        reviewedAt: reviewedAt,
      );
    }
    return map;
  }

  Future<KanaProgress?> getSingleKanaProgress(String char, String mode) async {
    final rows = await _db.query(
      'kana_progress',
      where: 'char = ? AND mode = ?',
      whereArgs: [char, mode],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final dueAt = row['due_at'] != null
        ? DateTime.fromMillisecondsSinceEpoch(row['due_at'] as int)
        : null;
    final reviewedAt = row['reviewed_at'] != null
        ? DateTime.fromMillisecondsSinceEpoch(row['reviewed_at'] as int)
        : null;
    return KanaProgress(
      char: char,
      mode: mode,
      dueAt: dueAt,
      intervalDays: (row['interval_days'] as num).toDouble(),
      ease: (row['ease'] as num).toDouble(),
      reps: row['reps'] as int,
      lapses: row['lapses'] as int,
      reviewedAt: reviewedAt,
    );
  }

  Future<void> saveKanaReview({
    required String char,
    required String mode,
    required ReviewRating rating,
    DateTime? now,
  }) async {
    final referenceTime = now ?? DateTime.now();
    final current = await getSingleKanaProgress(char, mode);
    final schedule = scheduleReview(
      rating: rating,
      reps: current?.reps ?? 0,
      intervalDays: current?.intervalDays ?? 0,
      ease: current?.ease ?? 2.5,
      lapses: current?.lapses ?? 0,
      now: referenceTime,
    );
    await _db.insert(
      'kana_progress',
      {
        'char': char,
        'mode': mode,
        'due_at': schedule.dueAt.millisecondsSinceEpoch,
        'interval_days': schedule.intervalDays,
        'ease': schedule.ease,
        'reps': schedule.reps,
        'lapses': schedule.lapses,
        'reviewed_at': referenceTime.millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Counts reviewed kana that are due again.
  ///
  /// Pass [chars] to restrict the count to one script or row, which the Kana
  /// screen does so its badge matches the selected Hiragana/Katakana toggle.
  Future<int> getDueKanaCount({
    String? mode,
    List<String>? chars,
    DateTime? now,
  }) async {
    final referenceTime = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final clauses = <String>[];
    final args = <Object?>[];

    if (mode != null) {
      clauses.add('mode = ?');
      args.add(mode);
    }
    if (chars != null) {
      if (chars.isEmpty) return 0;
      clauses.add('char IN (${List.filled(chars.length, '?').join(', ')})');
      args.addAll(chars);
    }
    clauses.add('(due_at IS NULL OR due_at <= ?)');
    args.add(referenceTime);

    final rows = await _db.query(
      'kana_progress',
      columns: ['COUNT(*) as due_count'],
      where: clauses.join(' AND '),
      whereArgs: args,
    );
    if (rows.isEmpty) return 0;
    return (rows.first['due_count'] as num?)?.toInt() ?? 0;
  }

  // ------------------------------------------------------------- Story path

  static PathLessonProgress _pathLessonFromRow(Map<String, Object?> row) =>
      PathLessonProgress(
        lessonId: '${row['id']}',
        status: '${row['status'] ?? 'ready'}',
        stars: (row['stars'] as num?)?.toInt() ?? 0,
        contentJson: row['content_json'] as String?,
        contentSource: '${row['content_source'] ?? 'static'}',
        generatedAt: (row['generated_at'] as num?)?.toInt(),
        flagged: ((row['flagged'] as num?)?.toInt() ?? 0) == 1,
        completedAt: (row['completed_at'] as num?)?.toInt(),
      );

  Future<Map<String, PathLessonProgress>> getPathLessons() async {
    final rows = await _db.query('path_lessons');
    return {
      for (final row in rows) '${row['id']}': _pathLessonFromRow(row),
    };
  }

  Future<PathLessonProgress?> getPathLesson(String lessonId) async {
    final rows = await _db.query(
      'path_lessons',
      where: 'id = ?',
      whereArgs: [lessonId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _pathLessonFromRow(rows.first);
  }

  Future<void> savePathLessonProgress(PathLessonProgress progress) async {
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'path_lessons',
        where: 'id = ?',
        whereArgs: [progress.lessonId],
        limit: 1,
      );
      final existing = rows.isEmpty ? null : _pathLessonFromRow(rows.first);
      final keepDone = existing?.isDone ?? false;
      final status = keepDone ? 'done' : progress.status;
      final stars = (existing?.stars ?? 0) > progress.stars
          ? existing!.stars
          : progress.stars;
      await txn.insert('path_lessons', {
        'id': progress.lessonId,
        'status': status,
        'stars': stars,
        'content_json': progress.contentJson ?? existing?.contentJson,
        'content_source':
            progress.contentJson != null || !keepDone
            ? progress.contentSource
            : existing?.contentSource ?? 'static',
        'generated_at': progress.generatedAt ?? existing?.generatedAt,
        'flagged': (progress.flagged || (existing?.flagged ?? false)) ? 1 : 0,
        'completed_at': progress.completedAt ?? existing?.completedAt,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> completePathLesson({
    required String lessonId,
    required int stars,
    double? accuracy,
    int? mistakes,
    int? totalExercises,
    int? durationSeconds,
    DateTime? now,
  }) async {
    final completedAt = (now ?? DateTime.now()).millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'path_lessons',
        where: 'id = ?',
        whereArgs: [lessonId],
        limit: 1,
      );
      final existing = rows.isEmpty ? null : _pathLessonFromRow(rows.first);
      final bestStars = stars > (existing?.stars ?? 0)
          ? stars
          : existing?.stars ?? 0;
      await txn.insert('path_lessons', {
        'id': lessonId,
        'status': 'done',
        'stars': bestStars,
        'content_json': existing?.contentJson,
        'content_source': existing?.contentSource ?? 'static',
        'generated_at': existing?.generatedAt,
        'flagged': (existing?.flagged ?? false) ? 1 : 0,
        'completed_at': completedAt,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert('path_lesson_attempts', {
        'lesson_id': lessonId,
        'stars': stars.clamp(0, 3),
        'accuracy': (accuracy ?? 0).clamp(0.0, 1.0),
        'mistakes': mistakes ?? 0,
        'total_exercises': totalExercises ?? 0,
        'duration_seconds': durationSeconds ?? 0,
        'completed_at': completedAt,
      });
    });
  }

  Future<List<PathLessonAttempt>> getPathLessonAttempts({
    String? lessonId,
    int limit = 200,
  }) async {
    final rows = await _db.query(
      'path_lesson_attempts',
      where: lessonId != null ? 'lesson_id = ?' : null,
      whereArgs: lessonId != null ? [lessonId] : null,
      orderBy: 'completed_at DESC, id DESC',
      limit: limit,
    );
    return [
      for (final row in rows)
        PathLessonAttempt(
          id: (row['id'] as num?)?.toInt(),
          lessonId: '${row['lesson_id']}',
          stars: (row['stars'] as num?)?.toInt() ?? 0,
          accuracy: (row['accuracy'] as num?)?.toDouble() ?? 0,
          mistakes: (row['mistakes'] as num?)?.toInt() ?? 0,
          totalExercises: (row['total_exercises'] as num?)?.toInt() ?? 0,
          durationSeconds: (row['duration_seconds'] as num?)?.toInt() ?? 0,
          completedAt: (row['completed_at'] as num?)?.toInt() ?? 0,
        ),
    ];
  }

  Future<int> getPathLessonAttemptCount(String lessonId) async {
    final rows = await _db.query(
      'path_lesson_attempts',
      columns: ['COUNT(*) AS attempt_count'],
      where: 'lesson_id = ?',
      whereArgs: [lessonId],
    );
    if (rows.isEmpty) return 0;
    return (rows.first['attempt_count'] as num?)?.toInt() ?? 0;
  }

  /// Marks nodes as done without stars. Used when placement starts the learner
  /// further along the path.
  Future<void> markPathNodesDone(Iterable<String> nodeIds) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      for (final id in nodeIds) {
        final existing = await txn.query(
          'path_lessons',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (existing.isEmpty) {
          await txn.insert('path_lessons', {
            'id': id,
            'status': 'done',
            'stars': 0,
            'content_source': 'static',
            'flagged': 0,
            'completed_at': now,
          });
        } else {
          await txn.update(
            'path_lessons',
            {'status': 'done', 'completed_at': now},
            where: 'id = ? AND status != ?',
            whereArgs: [id, 'done'],
          );
        }
      }
    });
  }

  /// Carries progress over to lessons that were cut into several: a finished
  /// lesson counts for all its [parts]. Its AI text was written for all words
  /// at once, so it is dropped.
  Future<void> splitPathLessons(Map<String, List<String>> parts) async {
    await _db.transaction((txn) async {
      for (final MapEntry(:key, :value) in parts.entries) {
        final rows = await txn.query(
          'path_lessons',
          where: 'id = ?',
          whereArgs: [key],
          limit: 1,
        );
        if (rows.isEmpty) continue;
        await txn.update(
          'path_lessons',
          {'content_json': null, 'content_source': 'static'},
          where: 'id = ?',
          whereArgs: [key],
        );
        if (rows.first['status'] != 'done') continue;
        for (final id in value.skip(1)) {
          await txn.insert('path_lessons', {
            ...rows.first,
            'id': id,
            'content_json': null,
            'content_source': 'static',
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
    });
  }

  /// Drops all AI-written lesson text, for example when it is in another
  /// language than the path is now. It gets written again.
  Future<void> dropPathContent() async {
    await _db.transaction((txn) async {
      await txn.update('path_lessons', {
        'content_json': null,
        'content_source': 'static',
        'generated_at': null,
      });
      await txn.delete('path_jobs');
    });
  }

  Future<void> savePathContent({
    required String lessonId,
    required String contentJson,
    required String source,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.insert('path_lessons', {
      'id': lessonId,
      'status': 'ready',
      'stars': 0,
      'content_json': contentJson,
      'content_source': source,
      'generated_at': now,
      'flagged': 0,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await _db.update(
      'path_lessons',
      {
        'content_json': contentJson,
        'content_source': source,
        'generated_at': now,
        'flagged': 0,
      },
      where: 'id = ?',
      whereArgs: [lessonId],
    );
  }

  /// Rejects one AI sentence set and falls back to the fixed lesson.
  Future<void> flagPathLesson(String lessonId) async {
    await _db.update(
      'path_lessons',
      {'flagged': 1, 'content_json': null, 'content_source': 'static'},
      where: 'id = ?',
      whereArgs: [lessonId],
    );
  }

  static PathWordStat _pathWordStatFromRow(Map<String, Object?> row) {
    final skills = <PathSkill, PathSkillStat>{};
    final rawSkills = row['skills_json'] as String?;
    if (rawSkills != null && rawSkills.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawSkills);
        if (decoded is Map<String, dynamic>) {
          for (final entry in decoded.entries) {
            final value = entry.value;
            if (value is Map) {
              skills[PathSkill.fromWire(entry.key)] = PathSkillStat.fromJson(
                Map<String, dynamic>.from(value),
              );
            }
          }
        }
      } catch (_) {
        // Corrupt skill history must not break the path.
      }
    }
    return PathWordStat(
      wordId: '${row['word_id']}',
      seen: (row['seen'] as num?)?.toInt() ?? 0,
      wrong: (row['wrong'] as num?)?.toInt() ?? 0,
      lastWrongAt: (row['last_wrong_at'] as num?)?.toInt(),
      correctStreak: (row['correct_streak'] as num?)?.toInt() ?? 0,
      lastSeenAt: (row['last_seen_at'] as num?)?.toInt(),
      dueAt: (row['due_at'] as num?)?.toInt(),
      intervalDays: (row['interval_days'] as num?)?.toDouble() ?? 0,
      ease: (row['ease'] as num?)?.toDouble() ?? 2.5,
      reps: (row['reps'] as num?)?.toInt() ?? 0,
      lapses: (row['lapses'] as num?)?.toInt() ?? 0,
      skills: Map.unmodifiable(skills),
    );
  }

  Future<Map<String, PathWordStat>> getPathWordStats() async {
    final rows = await _db.query('path_word_stats');
    return {
      for (final row in rows)
        '${row['word_id']}': _pathWordStatFromRow(row),
    };
  }

  Future<void> recordPathWordResult({
    required String wordId,
    required bool correct,
    PathSkill skill = PathSkill.recognition,
    DateTime? now,
  }) async {
    final reference = now ?? DateTime.now();
    final nowMillis = reference.millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'path_word_stats',
        where: 'word_id = ?',
        whereArgs: [wordId],
        limit: 1,
      );
      final existing = rows.isEmpty ? null : _pathWordStatFromRow(rows.first);
      final nextStreak = correct ? (existing?.correctStreak ?? 0) + 1 : 0;
      final rating = !correct
          ? ReviewRating.again
          : nextStreak >= 3
          ? ReviewRating.easy
          : ReviewRating.good;
      var schedule = scheduleReview(
        rating: rating,
        reps: existing?.reps ?? 0,
        intervalDays: existing?.intervalDays ?? 0,
        ease: existing?.ease ?? 2.5,
        lapses: existing?.lapses ?? 0,
        now: reference,
      );
      // A lesson asks a word several times. Only a review that was due moves
      // it further out, or the word would be gone for weeks after one lesson.
      final due = existing?.dueAt;
      if (correct && due != null && due > nowMillis) {
        schedule = ReviewSchedule(
          dueAt: DateTime.fromMillisecondsSinceEpoch(due),
          intervalDays: existing!.intervalDays,
          ease: existing.ease,
          reps: existing.reps,
          lapses: existing.lapses,
          known: existing.intervalDays >= 1,
        );
      }

      final skills = Map<PathSkill, PathSkillStat>.from(
        existing?.skills ?? const <PathSkill, PathSkillStat>{},
      );
      final previousSkill = skills[skill];
      skills[skill] = PathSkillStat(
        seen: (previousSkill?.seen ?? 0) + 1,
        wrong: (previousSkill?.wrong ?? 0) + (correct ? 0 : 1),
        correctStreak: correct ? (previousSkill?.correctStreak ?? 0) + 1 : 0,
        lastSeenAt: nowMillis,
        lastWrongAt: correct ? previousSkill?.lastWrongAt : nowMillis,
      );

      await txn.insert('path_word_stats', {
        'word_id': wordId,
        'seen': (existing?.seen ?? 0) + 1,
        'wrong': (existing?.wrong ?? 0) + (correct ? 0 : 1),
        'last_wrong_at': correct ? existing?.lastWrongAt : nowMillis,
        'correct_streak': nextStreak,
        'last_seen_at': nowMillis,
        'due_at': schedule.dueAt.millisecondsSinceEpoch,
        'interval_days': schedule.intervalDays,
        'ease': schedule.ease,
        'reps': schedule.reps,
        'lapses': schedule.lapses,
        'skills_json': jsonEncode({
          for (final entry in skills.entries)
            entry.key.wire: entry.value.toJson(),
        }),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.update(
        'flashcards',
        {
          'due_at': schedule.dueAt.millisecondsSinceEpoch,
          'interval_days': schedule.intervalDays,
          'ease': schedule.ease,
          'reps': schedule.reps,
          'lapses': schedule.lapses,
          'known': schedule.known ? 1 : 0,
          'reviewed_at': nowMillis,
        },
        where: 'word_id = ?',
        whereArgs: [wordId],
      );
    });
  }

  /// Ties the cards of the path decks to their words by their Japanese front
  /// and gives them the word's schedule. [wordIds] maps writing to word id.
  Future<void> linkPathCards(Map<String, String> wordIds) async {
    await _db.transaction((txn) async {
      for (final MapEntry(:key, :value) in wordIds.entries) {
        await txn.rawUpdate(
          'UPDATE flashcards SET word_id = ? WHERE word_id IS NULL AND '
          'front = ? AND set_id IN (SELECT id FROM flashcard_sets '
          'WHERE conversation_id IS NULL)',
          [value, key],
        );
        final stats = await txn.query(
          'path_word_stats',
          where: 'word_id = ? AND due_at IS NOT NULL',
          whereArgs: [value],
          limit: 1,
        );
        if (stats.isEmpty) continue;
        final stat = stats.first;
        await txn.update(
          'flashcards',
          {
            'due_at': stat['due_at'],
            'interval_days': stat['interval_days'],
            'ease': stat['ease'],
            'reps': stat['reps'],
            'lapses': stat['lapses'],
            'known': ((stat['interval_days'] as num?) ?? 0) >= 1 ? 1 : 0,
          },
          // A card that was reviewed itself later keeps its own schedule.
          where:
              'word_id = ? AND (reviewed_at IS NULL OR reviewed_at < ?)',
          whereArgs: [value, stat['last_seen_at'] ?? 0],
        );
      }
    });
  }

  Future<Map<String, PathJob>> getPathJobs() async {
    final rows = await _db.query('path_jobs');
    return {
      for (final row in rows)
        '${row['lesson_id']}': PathJob(
          lessonId: '${row['lesson_id']}',
          state: '${row['state']}',
          attempts: (row['attempts'] as num?)?.toInt() ?? 0,
          updatedAt: (row['updated_at'] as num?)?.toInt() ?? 0,
        ),
    };
  }

  Future<void> savePathJob(PathJob job) async {
    await _db.insert('path_jobs', {
      'lesson_id': job.lessonId,
      'state': job.state,
      'attempts': job.attempts,
      'updated_at': job.updatedAt,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deletePathJob(String lessonId) async {
    await _db.delete('path_jobs', where: 'lesson_id = ?', whereArgs: [lessonId]);
  }

  Future<Map<String, dynamic>?> getPathSession(String lessonId) async {
    final rows = await _db.query(
      'path_sessions',
      where: 'lesson_id = ?',
      whereArgs: [lessonId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    try {
      final decoded = jsonDecode('${rows.first['session_json']}');
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> savePathSession(
    String lessonId,
    Map<String, dynamic> session,
  ) async {
    await _db.insert('path_sessions', {
      'lesson_id': lessonId,
      'session_json': jsonEncode(session),
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, Map<String, dynamic>>> getPathSessions() async {
    final rows = await _db.query('path_sessions');
    final sessions = <String, Map<String, dynamic>>{};
    for (final row in rows) {
      try {
        final decoded = jsonDecode('${row['session_json']}');
        if (decoded is Map<String, dynamic>) {
          sessions['${row['lesson_id']}'] = {
            ...decoded,
            'updated_at': (row['updated_at'] as num?)?.toInt(),
          };
        }
      } catch (_) {
        // Ignore a corrupt session; the lesson simply starts from the top.
      }
    }
    return sessions;
  }

  Future<void> clearPathSession(String lessonId) async {
    await _db.delete(
      'path_sessions',
      where: 'lesson_id = ?',
      whereArgs: [lessonId],
    );
  }

  /// Adds path words to the deck "Pfad: unit", creating it on first use.
  /// Existing fronts are skipped by [addFlashcardToSet], so revisiting a lesson
  /// does not duplicate cards.
  Future<String> savePathFlashcardSet({
    required String title,
    required List<Map<String, dynamic>> cards,
  }) async {
    final existing = await _db.query(
      'flashcard_sets',
      columns: ['id'],
      where: 'title = ? AND conversation_id IS NULL',
      whereArgs: [title],
      limit: 1,
    );
    final setId = existing.isNotEmpty
        ? '${existing.first['id']}'
        : await createFlashcardDeck(title: title);
    for (final card in cards) {
      final front = '${card['front'] ?? ''}'.trim();
      final back = '${card['back'] ?? ''}'.trim();
      if (front.isEmpty || back.isEmpty) continue;
      await addFlashcardToSet(setId: setId, front: front, back: back);
    }
    await linkPathCards({
      for (final card in cards)
        if (card['word_id'] != null)
          '${card['front']}'.trim(): '${card['word_id']}',
    });
    return setId;
  }
}
