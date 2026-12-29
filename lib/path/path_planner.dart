import '../ai/ai_json.dart';
import '../study/learning_language.dart';
import 'path_models.dart';
import 'path_order.dart';

/// Lets the model put the units of a course in the order that serves the
/// learner. It only sorts what is there; [parse] drops everything it made up.
abstract final class PathPlanner {
  static const systemPrompt =
      'You plan a language course. You answer with exactly one JSON object and '
      'nothing else.';

  static String prompt(
    PathCurriculum curriculum, {
    required LearningLanguage learning,
    required String goal,
    required List<String> interests,
    required String notes,
  }) {
    String line(String text) {
      final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
      return flat.length <= 200 ? flat : flat.substring(0, 200);
    }

    return [
      'A learner is starting ${learning.englishName}.',
      if (goal.trim().isNotEmpty) 'Why they learn it: ${line(goal)}',
      if (interests.isNotEmpty) 'They like: ${line(interests.join(', '))}',
      if (notes.trim().isNotEmpty) 'Also: ${line(notes)}',
      '',
      'Units, as id: title (lessons)',
      for (final unit in curriculum.units.skip(basicUnits(curriculum)))
        if (unit.nodes.any((node) => node.isLesson))
          '${unit.id}: ${unit.title} (${[for (final node in unit.nodes)
            if (node.isLesson) node.title].join(', ')})',
      '',
      'Which $picks units does this learner need first for their reason? Most '
          'urgent first.',
      'JSON: {"first":["id","id"]}',
    ].join('\n');
  }

  /// The model only picks the most urgent units. Sorting the whole list is too
  /// much for a small model, which then just copies it.
  static const int picks = 5;

  /// The picked ids, most urgent first, or null when the reply is of no use.
  static List<String>? parse(String reply, PathCurriculum curriculum) {
    final first = decodeJsonObject(reply)?['first'];
    if (first is! List) return null;
    final known = {
      for (final unit in curriculum.units.skip(basicUnits(curriculum))) unit.id,
    };
    final ids = <String>{
      for (final id in first)
        if (known.contains('$id'.trim())) '$id'.trim(),
    };
    return ids.isEmpty ? null : ids.take(picks).toList(growable: false);
  }
}
