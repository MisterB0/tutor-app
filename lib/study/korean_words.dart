import '../l10n/app_localizations.dart';
import '../path/curriculum.dart';
import '../path/path_models.dart';
import 'learning_language.dart';

/// The words of the Korean course with their meaning in German, or in English
/// for every other app language: the course has no others.
Future<List<PathWord>> loadKoreanWords(AppLanguage language) async {
  final course = await Curriculum.load(
    language == AppLanguage.german ? 'de' : 'en',
    learning: LearningLanguage.korean,
  );
  return course.allWords;
}
