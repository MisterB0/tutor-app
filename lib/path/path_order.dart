import 'path_models.dart';

/// The units every learner does first: both kana scripts, greetings and
/// introducing oneself.
const int _basics = 4;

/// What a goal is recognised by (English from the placement chat, German from a
/// hand-written profile) and how much it wants each of the later units.
const _topics = <(String, Map<String, int>)>[
  (
    r'travel|trip|vacation|holiday|visit|sightsee|reise|urlaub',
    {'u8': 3, 'u5': 2, 'u6': 1, 'u11': 1},
  ),
  (r'food|eat|cook|restaurant|drink|essen|kochen', {'u6': 3, 'u5': 1}),
  (r'shop|buy|cloth|fashion|einkauf|kaufen|kleidung|mode', {'u12': 3, 'u5': 3}),
  (
    r'work|job|daily|friend|talk|convers|anime|manga|game|arbeit|alltag|freund',
    {'u7': 3, 'u10': 1},
  ),
  (r'famil|partner|parent|eltern', {'u9': 3}),
  (r'hobb|sport|music|musik|anime|manga|game|freund|friend', {'u13': 2}),
  (r'health|doctor|sick|gesund|arzt', {'u14': 3}),
];

/// [curriculum] with the units that fit [goal] moved forward, numbered in their
/// new order. Without a recognised goal the order stays.
PathCurriculum orderForGoal(PathCurriculum curriculum, String goal) {
  final text = goal.toLowerCase();
  final score = <String, int>{};
  for (final (words, units) in _topics) {
    if (!RegExp('\\b($words)').hasMatch(text)) continue;
    for (final MapEntry(:key, :value) in units.entries) {
      score[key] = (score[key] ?? 0) + value;
    }
  }
  if (score.isEmpty) return curriculum;
  final later = curriculum.units.skip(_basics).toList()
    ..sort((a, b) {
      final byScore = (score[b.id] ?? 0) - (score[a.id] ?? 0);
      return byScore != 0 ? byScore : a.order - b.order;
    });
  final units = [...curriculum.units.take(_basics), ...later];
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
