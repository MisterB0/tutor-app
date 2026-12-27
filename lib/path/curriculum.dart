import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../study/learning_language.dart';
import 'lesson_validator.dart';
import 'path_models.dart';

/// Loads the fixed Story path content from `assets/path/curriculum.json`.
///
/// The parser is separated from [load] so the whole curriculum can be built and
/// checked in pure Dart tests without a Flutter asset bundle.
abstract final class Curriculum {
  static const String assetPath = 'assets/path/curriculum.json';

  /// The curriculum is written with German titles and English translations.
  /// This file holds, per language, what each of those texts is in it.
  static const String textsPath = 'assets/path/curriculum_l10n.json';

  /// The course of [learning]; the Japanese one is [assetPath], the others
  /// are shorter starter courses beside it.
  static String assetFor(LearningLanguage learning) => learning.isJapanese
      ? assetPath
      : 'assets/path/curriculum_${learning.code}.json';

  /// [language] is `de` or `en`; the English course also takes the app's
  /// other language codes.
  static Future<PathCurriculum> load(
    String language, {
    LearningLanguage learning = LearningLanguage.japanese,
  }) async {
    // English cannot explain the English course; German is what it is in.
    if (learning == LearningLanguage.english && language == 'en') {
      language = 'de';
    }
    final raw = await rootBundle.loadString(assetFor(learning));
    final texts = jsonDecode(await rootBundle.loadString(textsPath)) as Map;
    return parse(
      raw,
      language: language,
      texts: Map<String, String>.from(texts[language] as Map),
    );
  }

  /// Fields that are shown in the learner's language.
  static const Set<String> _translated = {
    'title',
    'subtitle',
    'explanation',
    'meaning',
    'en',
  };

  static PathCurriculum parse(
    String source, {
    String language = 'de',
    Map<String, String> texts = const {},
  }) {
    final decoded = jsonDecode(
      source,
      reviver: texts.isEmpty
          ? null
          : (key, value) =>
                _translated.contains(key) ? texts[value] ?? value : value,
    );
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('The path curriculum must be a JSON object.');
    }
    final rawUnits = decoded['units'];
    if (rawUnits is! List) {
      throw const FormatException('The path curriculum has no units.');
    }
    final units = <PathUnit>[];
    for (final rawUnit in rawUnits.whereType<Map<String, dynamic>>()) {
      final unitId = '${rawUnit['id'] ?? ''}'.trim();
      if (unitId.isEmpty) continue;
      final nodes = <PathNode>[];
      final rawNodes = rawUnit['nodes'];
      if (rawNodes is List) {
        var order = 0;
        for (final rawNode in rawNodes.whereType<Map<String, dynamic>>()) {
          final id = '${rawNode['id'] ?? ''}'.trim();
          final kindName =
              '${rawNode['kind'] ?? (rawUnit['kind'] == 'kana' ? 'kana' : 'lesson')}';
          final kind = switch (kindName) {
            'kana' => PathNodeKind.kana,
            'review' => PathNodeKind.review,
            _ => PathNodeKind.lesson,
          };
          final title = '${rawNode['title'] ?? ''}'.trim();
          if (id.isEmpty || title.isEmpty) continue;
          PathLesson? lesson;
          if (kind != PathNodeKind.kana) {
            final withUnit = <String, dynamic>{...rawNode, 'unit_id': unitId};
            lesson = PathLesson.fromJson(withUnit);
          }
          nodes.add(
            PathNode(
              id: id,
              unitId: unitId,
              kind: kind,
              title: title,
              order: order++,
              lesson: lesson,
              kanaRowId: '${rawNode['kana_row'] ?? ''}'.trim().isEmpty
                  ? null
                  : '${rawNode['kana_row']}'.trim(),
              kanaScript: '${rawNode['script'] ?? ''}'.trim().isEmpty
                  ? null
                  : '${rawNode['script']}'.trim(),
            ),
          );
        }
      }
      units.add(
        PathUnit(
          id: unitId,
          order: (rawUnit['order'] as num?)?.toInt() ?? units.length + 1,
          title: '${rawUnit['title'] ?? ''}'.trim(),
          subtitle: '${rawUnit['subtitle'] ?? ''}'.trim(),
          nodes: nodes,
        ),
      );
    }
    units.sort((a, b) => a.order.compareTo(b.order));
    return PathCurriculum(units: units, language: language);
  }
}

extension PathCurriculumContent on PathCurriculum {
  /// Words taught by a lesson node. Review nodes gather the words of the
  /// lessons they rehearse, in their original order.
  List<PathWord> wordsFor(PathNode node) {
    final lesson = node.lesson;
    if (lesson == null) return const [];
    if (!lesson.isReview) return lesson.words;
    final seen = <String>{};
    final words = <PathWord>[];
    for (final id in lesson.reviewOf) {
      final source = lessonById(id);
      for (final word in source?.words ?? const <PathWord>[]) {
        if (seen.add(word.id)) words.add(word);
      }
    }
    return words;
  }

  /// All words taught by a unit, in node order and without duplicates.
  List<PathWord> wordsInUnit(PathUnit unit) {
    final seen = <String>{};
    final words = <PathWord>[];
    for (final node in unit.nodes) {
      for (final word in wordsFor(node)) {
        if (seen.add(word.id)) words.add(word);
      }
    }
    return words;
  }

  /// Sentences used by a lesson node. Review nodes combine the fixed sentences
  /// of the lessons they rehearse.
  List<PathSentence> sentencesFor(PathNode node) {
    final lesson = node.lesson;
    if (lesson == null) return const [];
    if (!lesson.isReview) return lesson.sentences;
    final seen = <String>{};
    final sentences = <PathSentence>[];
    for (final id in lesson.reviewOf) {
      final source = lessonById(id);
      for (final sentence in source?.sentences ?? const <PathSentence>[]) {
        if (seen.add(sentence.ja)) sentences.add(sentence);
      }
    }
    return sentences;
  }

  /// A review node reads one dialogue from its source lessons.
  List<PathDialogueLine> dialogueFor(PathNode node) {
    final lesson = node.lesson;
    if (lesson == null) return const [];
    if (!lesson.isReview) return lesson.dialogue;
    for (final id in lesson.reviewOf) {
      final source = lessonById(id);
      if (source != null && source.dialogue.isNotEmpty) return source.dialogue;
    }
    return const [];
  }

  /// The sentences and dialogue a lesson is really built from.
  ///
  /// Checked AI sentences come first and fixed ones fill the remaining places,
  /// starting with those for words the AI sentences leave out. Kana, review and
  /// flagged lessons, and anything unreadable, use the fixed content.
  PathLessonContent contentFor(PathNode node, [PathLessonProgress? progress]) {
    final fixed = PathLessonContent(
      sentences: sentencesFor(node),
      dialogue: dialogueFor(node),
    );
    if (!node.isPersonalizable ||
        progress == null ||
        progress.lessonId != node.id ||
        progress.flagged ||
        !progress.hasAiContent) {
      return fixed;
    }
    final ai = progress.aiContent;
    if (ai == null || ai.sentences.length < LessonValidator.minSentences) {
      return fixed;
    }
    final sentences = [...ai.sentences];
    final used = {for (final s in sentences) LessonValidator.compact(s.ja)};
    final covered = {for (final s in sentences) ...s.wordIds};
    bool addsWord(PathSentence s) =>
        s.wordIds.any((id) => !covered.contains(id));
    final fill = [
      ...fixed.sentences.where(addsWord),
      ...fixed.sentences.where((sentence) => !addsWord(sentence)),
    ];
    for (final sentence in fill) {
      if (sentences.length >= fixed.sentences.length) break;
      if (used.add(LessonValidator.compact(sentence.ja))) {
        sentences.add(sentence);
      }
    }
    return PathLessonContent(
      sentences: List.unmodifiable(sentences),
      dialogue: ai.dialogue.isEmpty ? fixed.dialogue : ai.dialogue,
    );
  }

  /// Grammar notes shown before a review node's exercises.
  List<PathDrill> drillsFor(PathNode node) {
    final lesson = node.lesson;
    if (lesson == null) return const [];
    if (!lesson.isReview) return lesson.drills;
    return [for (final id in lesson.reviewOf) ...?lessonById(id)?.drills];
  }

  List<PathGrammarPoint> grammarFor(PathNode node) {
    final lesson = node.lesson;
    if (lesson == null) return const [];
    if (!lesson.isReview) return lesson.grammar;
    final seen = <String>{};
    final points = <PathGrammarPoint>[];
    for (final id in lesson.reviewOf) {
      final source = lessonById(id);
      for (final point in source?.grammar ?? const <PathGrammarPoint>[]) {
        if (seen.add(point.title)) points.add(point);
      }
    }
    return points;
  }

  /// All words known before [node], used to build plausible distractors.
  List<PathWord> knownWordsBefore(PathNode node) {
    final words = wordsBefore(node);
    for (final candidate in nodes) {
      if (identical(candidate, node)) break;
      for (final word in wordsFor(candidate)) {
        if (!words.any((existing) => existing.id == word.id)) words.add(word);
      }
    }
    return words;
  }
}
