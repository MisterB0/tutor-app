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
      return flat.length <= 400 ? flat : flat.substring(0, 400);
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
      'Put all of these units in the best order for this learner. First what '
          'they need soonest for their reason, last what helps them least. '
          'The list above is not sorted for them. Use every id once.',
      'JSON: {"order":["id","id"]}',
    ].join('\n');
  }

  /// The ids in the model's order, or null when the reply is of no use. Ids it
  /// left out are placed by [orderForGoal].
  static List<String>? parse(String reply, PathCurriculum curriculum) {
    final order = decodeJsonObject(reply)?['order'];
    if (order is! List) return null;
    final known = [
      for (final unit in curriculum.units.skip(basicUnits(curriculum))) unit.id,
    ];
    final ids = <String>{
      for (final id in order)
        if (known.contains('$id'.trim())) '$id'.trim(),
    }.toList(growable: false);
    // The whole list as it was: a small model copied it instead of sorting.
    return ids.isEmpty || ids.join() == known.join() ? null : ids;
  }
}
