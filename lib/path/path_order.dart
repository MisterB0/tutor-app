import 'dart:math';

import 'path_models.dart';
import 'path_progress.dart';
import 'placement.dart';

/// The units every learner does first: greetings and introducing oneself, in
/// the Japanese course also both kana scripts.
int basicUnits(PathCurriculum curriculum) =>
    Placement.hasKana(curriculum) ? 4 : 2;

/// The same topic in the courses without kana, as the number of their unit. The
/// topics below are written with the Japanese ids.
const _elsewhere = {
  'u5': 3,
  'u6': 4,
  'u7': 6,
  'u8': 7,
  'u9': 5,
  'u10': 8,
  'u11': 9,
  'u12': 10,
  'u13': 11,
  'u14': 12,
  'u15': 13,
  'u16': 14,
  'u17': 15,
};

/// What a goal is recognised by (English from the placement chat, German from a
/// hand-written profile) and how much it wants each of the later units.
const _travel = r'travel|trip|vacation|holiday|visit|sightsee|reise|urlaub';
const _topics = <(String, Map<String, int>)>[
  (
    _travel,
    {'u8': 3, 'u15': 3, 'u16': 3, 'u5': 2, 'u17': 2, 'u6': 1, 'u11': 1},
  ),
  (r'food|eat|cook|restaurant|drink|essen|kochen', {'u6': 3, 'u5': 1}),
  (
    r'shop|buy|cloth|fashion|einkauf|kaufen|kleidung|mode\b',
    {'u12': 3, 'u5': 3},
  ),
  (
    r'work|job|daily|friend|talk|convers|anime|manga|game|arbeit|alltag|freund',
    {'u7': 3, 'u10': 1},
  ),
  (r'famil|partner|parent|eltern', {'u9': 3}),
  (r'hobb|sport|music|musik|anime|manga|game|freund|friend', {'u13': 2}),
  (r'health|doctor|sick|gesund|arzt', {'u14': 3, 'u17': 2}),
];

/// The units still open after the start chat, in the order the path will have.
List<PathUnit> unitsAhead(PathCurriculum curriculum, PlacementResult result) {
  final skipped = PathProgress.nodesBeforeUnit(
    curriculum,
    result.startUnit.id,
  ).toSet();
  return [
    for (final unit in orderForGoal(
      curriculum,
      '${result.wish} ${result.interests.join(' ')}',
      result.order,
      skipped,
    ).units)
      if (!unit.nodes.any((node) => skipped.contains(node.id))) unit,
  ];
}

/// [curriculum] with the units that fit the learner moved forward, numbered in
/// their new order. [planned] is what the model decided; without it, [goal] is
/// searched for known words. Without either the order stays. Units with a step
/// in [done] come before the others, so a new order never locks one the learner
/// is in the middle of.
PathCurriculum orderForGoal(
  PathCurriculum curriculum,
  String goal, [
  List<String> planned = const [],
  Set<String> done = const {},
]) {
  final basics = basicUnits(curriculum);
  final text = goal.toLowerCase();
  final kana = Placement.hasKana(curriculum);
  final prefix = curriculum.units.isEmpty
      ? ''
      : curriculum.units.first.id.replaceAll(RegExp(r'\d'), '');
  String local(String id) => kana ? id : '$prefix${_elsewhere[id]}';
  bool wants(String words) => RegExp('\\b($words)').hasMatch(text);
  final score = <String, int>{};
  for (final (words, units) in _topics) {
    if (!wants(words)) continue;
    for (final MapEntry(:key, :value) in units.entries) {
      final id = local(key);
      score[id] = (score[id] ?? 0) + value;
    }
  }
  if (score.isEmpty && planned.isEmpty) return curriculum;
  // The model's order leads. A known word moves its units up a few places, so
  // that what the goal clearly asks for is not lost when the model misses it.
  double placeOf(String id) {
    final index = planned.indexOf(id);
    return ((index < 0 ? planned.length : index) - (score[id] ?? 0)).toDouble();
  }

  // Models put prices and ordering food late for a trip. Both come right after
  // finding the way, if not before.
  final travels = wants(_travel);
  double place(PathUnit unit) {
    final own = placeOf(unit.id);
    final behind = unit.id == local('u5')
        ? 0.1
        : unit.id == local('u6')
        ? 0.2
        : null;
    if (!travels || behind == null) return own;
    return min(own, placeOf(local('u8')) + behind);
  }

  int waiting(PathUnit unit) =>
      unit.nodes.any((node) => done.contains(node.id)) ? 0 : 1;

  final later = curriculum.units.skip(basics).toList()
    ..sort((a, b) {
      final byStart = waiting(a) - waiting(b);
      if (byStart != 0) return byStart;
      final byPlace = place(a).compareTo(place(b));
      return byPlace != 0 ? byPlace : a.order - b.order;
    });
  final units = [...curriculum.units.take(basics), ...later];
  return PathCurriculum(
    language: curriculum.language,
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
