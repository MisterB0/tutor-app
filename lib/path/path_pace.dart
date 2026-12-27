import 'dart:math' as math;

import 'curriculum.dart';
import 'path_models.dart';

/// New words a lesson introduces.
const int wordsPerLesson = 2;

/// Kana rows in one unit, between the word units.
const int _kanaRows = 3;

const Map<String, String> _review = {
  'de': 'Wiederholung',
  'es': 'Repaso',
  'fr': 'Révision',
  'it': 'Ripasso',
  'pt': 'Revisão',
  'ru': 'Повторение',
  'ja': '復習',
  'ko': '복습',
  'zh': '复习',
  'zh-Hant': '複習',
};

/// [written] cut into small steps: every written lesson becomes a unit of its
/// own with [wordsPerLesson] new words per lesson and a review, and the long
/// kana units are split up and spread between those.
///
/// A written lesson keeps its id for its first part, so stored progress still
/// fits. The written reviews of whole units are left out.
PathCurriculum pacePath(PathCurriculum written) {
  final review = _review[written.language] ?? 'Review';
  final units = <PathUnit>[];
  var kana = <PathUnit>[];
  var words = <PathUnit>[];

  // Kana chunk, then its share of the word units, and so on.
  void spread() {
    final between = kana.length > 1 ? kana.length - 1 : 1;
    var next = 0;
    for (final (index, chunk) in kana.indexed) {
      units.add(chunk);
      // At most two per gap, so added topics do not push the kana back.
      final end = math.min(
        (words.length * (index + 1) / between).round(),
        2 * (index + 1),
      );
      while (next < end && next < words.length) {
        units.add(words[next++]);
      }
    }
    units.addAll(words.skip(next));
    kana = [];
    words = [];
  }

  for (final unit in written.units) {
    if (unit.nodes.every((node) => node.isKana)) {
      if (words.isNotEmpty) spread();
      for (var at = 0; at < unit.nodes.length; at += _kanaRows) {
        final number = at ~/ _kanaRows + 1;
        final id = '${unit.id}_k$number';
        final rows = unit.nodes.skip(at).take(_kanaRows).toList();
        kana.add(
          _unit(id, '${unit.title} $number', unit.subtitle, [
            ...rows,
            if (rows.length > 1)
              PathNode(
                id: '${id}_r',
                unitId: id,
                kind: PathNodeKind.kana,
                title: review,
                order: rows.length,
                kanaRowId: rows.map((row) => row.kanaRowId).join(','),
                kanaScript: rows.first.kanaScript,
              ),
          ]),
        );
      }
    } else {
      for (final node in unit.nodes) {
        if (node.isLesson) words.add(_split(node, unit.title, review));
      }
    }
  }
  spread();

  return PathCurriculum(
    language: written.language,
    units: [
      for (final (index, unit) in units.indexed)
        PathUnit(
          id: unit.id,
          order: index + 1,
          title: unit.title,
          subtitle: unit.subtitle,
          nodes: unit.nodes,
        ),
    ],
  );
}

/// The ids the written lesson [id] became. Other ids stay as they are.
List<String> pacedIds(PathCurriculum written, String id) {
  final lesson = written.nodeById(id);
  if (lesson == null || !lesson.isLesson) return [id];
  return [for (final node in _split(lesson, '', '').nodes) node.id];
}

/// Kana reviews a learner with these [done] steps is already past, so that a
/// review added to the path does not pull them back.
List<String> passedKanaReviews(PathCurriculum paced, Set<String> done) {
  final nodes = paced.nodes;
  final last = nodes.lastIndexWhere((node) => done.contains(node.id));
  return [
    for (final (index, node) in nodes.indexed)
      if (node.isKanaReview &&
          !done.contains(node.id) &&
          (index < last ||
              paced
                  .unitById(node.unitId)!
                  .nodes
                  .every((row) => row.id == node.id || done.contains(row.id))))
        node.id,
  ];
}

PathUnit _unit(
  String id,
  String title,
  String subtitle,
  Iterable<PathNode> nodes,
) => PathUnit(
  id: id,
  order: 0,
  title: title,
  subtitle: subtitle,
  nodes: [
    for (final (index, node) in nodes.indexed)
      PathNode(
        id: node.id,
        unitId: id,
        kind: node.kind,
        title: node.title,
        order: index,
        lesson: node.lesson,
        kanaRowId: node.kanaRowId,
        kanaScript: node.kanaScript,
      ),
  ],
);

/// One written lesson as a unit of short lessons and their review.
PathUnit _split(PathNode node, String subtitle, String review) {
  final lesson = node.lesson!;
  final count = (lesson.words.length / wordsPerLesson).ceil().clamp(1, 99);
  final partOf = {
    for (final (index, word) in lesson.words.indexed)
      word.id: index ~/ wordsPerLesson,
  };
  // A sentence belongs to the part that teaches the last of its words.
  int partFor(PathSentence sentence) {
    var part = -1;
    for (final id in sentence.wordIds) {
      final of = partOf[id];
      if (of != null && of > part) part = of;
    }
    return part < 0 ? count - 1 : part;
  }

  PathNode part(int index) {
    final id = index == 0 ? node.id : '${node.id}_${index + 1}';
    final title = count == 1 ? node.title : '${node.title} ${index + 1}';
    return PathNode(
      id: id,
      unitId: node.id,
      kind: PathNodeKind.lesson,
      title: title,
      order: index,
      lesson: PathLesson(
        id: id,
        unitId: node.id,
        title: title,
        words: lesson.words
            .skip(index * wordsPerLesson)
            .take(wordsPerLesson)
            .toList(growable: false),
        grammar: index == 0 ? lesson.grammar : const [],
        sentences: [
          for (final sentence in lesson.sentences)
            if (partFor(sentence) == index) sentence,
        ],
        // Dialogue and grammar questions use the whole lesson, so they come
        // last.
        dialogue: index == count - 1 ? lesson.dialogue : const [],
        drills: index == count - 1 ? lesson.drills : const [],
      ),
    );
  }

  final parts = [for (var index = 0; index < count; index++) part(index)];
  final reviewId = '${node.id}_r';
  final reviewTitle = '$review: ${node.title}';
  return _unit(node.id, node.title, subtitle, [
    ...parts,
    if (count > 1)
      PathNode(
        id: reviewId,
        unitId: node.id,
        kind: PathNodeKind.review,
        title: reviewTitle,
        order: count,
        lesson: PathLesson(
          id: reviewId,
          unitId: node.id,
          title: reviewTitle,
          reviewOf: [for (final each in parts) each.id],
        ),
      ),
  ]);
}

/// Words to pick wrong answers from. The first lessons know too few yet, so
/// they borrow from what comes next.
extension PathDistractors on PathCurriculum {
  List<PathWord> distractorWordsFor(PathNode node) {
    final words = knownWordsBefore(node);
    final own = {for (final word in wordsFor(node)) word.id};
    for (final word in allWords) {
      if (words.length >= 4) break;
      if (!own.contains(word.id) &&
          !words.any((known) => known.id == word.id)) {
        words.add(word);
      }
    }
    return words;
  }
}
