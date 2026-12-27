import '../ai/ai_json.dart';
import '../ai/generation_coordinator.dart';
import '../l10n/app_localizations.dart';
import 'curriculum.dart';
import 'lesson_validator.dart';
import 'path_mastery.dart';
import 'path_models.dart';

/// Everything the model is told about one lesson. The app picks the words and
/// the goal; the model only writes sentences with them.
class PathLessonRequest {
  const PathLessonRequest({
    required this.newWords,
    required this.reviewWords,
    required this.grammar,
    required this.examples,
    required this.interests,
    required this.level,
    required this.notes,
    required this.maxSentenceLength,
    required this.allowKanji,
    required this.allowKatakana,
    this.translationLanguage = 'English',
  });

  static const int maxReviewWords = 4;

  final List<PathWord> newWords;

  /// Up to [maxReviewWords] earlier words the learner struggles with.
  final List<PathWord> reviewWords;
  final List<PathGrammarPoint> grammar;

  /// Fixed sentences that show the expected style.
  final List<PathSentence> examples;
  final List<String> interests;
  final String level;

  /// What the learner said about their difficulties in the placement.
  final String notes;
  final int maxSentenceLength;
  final bool allowKanji;
  final bool allowKatakana;

  /// What the model writes the "en" translations in.
  final String translationLanguage;

  List<PathWord> get allowedWords => [...newWords, ...reviewWords];

  factory PathLessonRequest.compose({
    required PathCurriculum curriculum,
    required PathNode node,
    required Map<String, PathWordStat> wordStats,
    required DateTime now,
    List<String> interests = const [],
    String level = '',
    String notes = '',
  }) {
    final newWords = curriculum.wordsFor(node);
    final newIds = {for (final word in newWords) word.id};

    // Only words from earlier lessons that were answered at least once.
    final review = [
      for (final word in curriculum.knownWordsBefore(node))
        if (!newIds.contains(word.id))
          if (wordStats[word.id] case final stat? when stat.needsReviewAt(now))
            (word: word, stat: stat),
    ];
    review.sort((a, b) {
      final byErrors = b.stat.errorRate.compareTo(a.stat.errorRate);
      return byErrors != 0
          ? byErrors
          : b.stat.priorityAt(now).compareTo(a.stat.priorityAt(now));
    });

    final upToNode = curriculum.nodes
        .takeWhile((candidate) => candidate.id != node.id)
        .followedBy([node]);
    return PathLessonRequest(
      newWords: newWords,
      reviewWords: [
        for (final entry in review.take(maxReviewWords)) entry.word,
      ],
      grammar: curriculum.grammarFor(node),
      examples: curriculum.sentencesFor(node).take(2).toList(growable: false),
      interests: [for (final interest in interests) _short(interest)],
      level: _short(level),
      notes: _short(notes, 220),
      // Short sentences for the first units of the written path.
      maxSentenceLength: node.id.startsWith(RegExp(r'u[1-4]_')) ? 25 : 40,
      allowKanji: upToNode.any(
        (candidate) =>
            curriculum
                .wordsFor(candidate)
                .any((word) => LessonValidator.hasKanji(word.writing)) ||
            curriculum
                .sentencesFor(candidate)
                .any((sentence) => LessonValidator.hasKanji(sentence.ja)),
      ),
      allowKatakana: upToNode.any(
        (candidate) => candidate.kanaScript == 'katakana',
      ),
      translationLanguage: AppLanguage.fromCode(
        curriculum.language,
      ).englishName,
    );
  }

  /// Settings are free text; keep them to one short line.
  static String _short(String text, [int length = 60]) {
    final line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return line.length <= length ? line : line.substring(0, length);
  }
}

/// Lets the model write the sentences of one lesson and checks the result.
abstract final class PathGenerator {
  static const String systemPrompt =
      'You write short, natural example sentences for a Japanese course. '
      'You always answer with exactly one JSON object and nothing else: '
      'no explanations, no markdown, no romaji.';

  static String buildPrompt(PathLessonRequest request) {
    String wordLine(PathWord word) =>
        '- ${word.id} | ${word.writing} | ${word.reading} | ${word.meaning}';
    final script = request.allowKanji
        ? 'Use only kanji that appear in the listed words.'
        : request.allowKatakana
        ? 'Write in hiragana, and katakana for loan words. No kanji.'
        : 'Write in hiragana only. No kanji and no katakana.';
    return [
      'Write 8 short Japanese sentences and 1 dialogue with 4 lines '
          'for one lesson.',
      if (request.level.isNotEmpty) 'Learner level: ${request.level}',
      if (request.notes.isNotEmpty)
        'About the learner, for choosing helpful sentences: ${request.notes}',
      if (request.interests.isNotEmpty)
        'The learner likes: ${request.interests.join(', ')}. '
            'Use these topics where they fit.',
      if (request.grammar.isNotEmpty) ...[
        'Grammar goal:',
        for (final point in request.grammar)
          '- ${point.title}: ${point.explanation}',
      ],
      'New words (id | writing | reading | meaning), use each one:',
      ...request.newWords.map(wordLine),
      if (request.reviewWords.isNotEmpty) ...[
        'Review words, use them where they fit:',
        ...request.reviewWords.map(wordLine),
      ],
      if (request.examples.isNotEmpty) ...[
        'Style examples, do not copy them:',
        for (final sentence in request.examples)
          '- ${sentence.ja} = ${sentence.en}',
      ],
      'Rules:',
      '- Every line in "sentences" is one complete, natural sentence that a '
          'Japanese speaker would really say.',
      '- Every sentence contains at least one listed word. Verbs and '
          'adjectives may be conjugated; use the polite ます and です forms.',
      '- "word_ids" holds only the ids of the listed words in that sentence.',
      '- Apart from the listed words, use only very common beginner words.',
      '- $script',
      '- Put a space between phrases, as in わたしは がくせいです。',
      '- At most ${request.maxSentenceLength} characters per sentence.',
      '- "reading" is the same sentence in kana. "en" is its meaning, '
          'always in ${request.translationLanguage}, whatever language the '
          'grammar goal is in.',
      '- All 8 sentences are different.',
      '- The dialogue alternates between speaker A and speaker B.',
      'Answer only with JSON in this structure:',
      '{"sentences":[{"ja":"...","reading":"...","en":"...",'
          '"word_ids":["..."]}],"dialogue":[{"speaker":"A","ja":"...",'
          '"reading":"...","en":"..."}]}',
    ].join('\n');
  }

  /// Returns checked content, or null when the reply is not good enough. The
  /// model gets one more try when its reply is not JSON.
  static Future<PathLessonContent?> generate(
    PathLessonRequest request,
    AskModel ask,
  ) async {
    final prompt = buildPrompt(request);
    final json =
        decodeJsonObject(await ask(prompt)) ??
        decodeJsonObject(await ask('$prompt$jsonRepairSuffix'));
    return LessonValidator.validate(
      json: json,
      allowedWords: request.allowedWords,
      maxSentenceLength: request.maxSentenceLength,
      allowKanji: request.allowKanji,
    );
  }

  static const String proofreadSystemPrompt =
      'You are a strict Japanese proofreader. You answer with exactly one JSON '
      'object and nothing else.';

  /// Lets the model check [content] with fresh eyes, in a conversation of its
  /// own. It can only remove text: sentences it does not clearly approve are
  /// dropped, and a dialogue goes as a whole. Null when too little is left.
  ///
  /// The validator cannot see wrong particles, counters or invented words. A
  /// small model makes such mistakes often, but finds most of them again.
  static Future<PathLessonContent?> proofread(
    PathLessonContent content,
    AskModel ask,
  ) async {
    final lines = [
      for (final sentence in content.sentences) (sentence.ja, sentence.en),
      for (final line in content.dialogue) (line.ja, line.en),
    ];
    final prompt = [
      'A learner will study these sentences. Check each one for wrong '
          'particles, wrong counters or numbers, invented words, a verb that '
          'does not fit its object, and a translation that does not match.',
      for (final (index, (ja, en)) in lines.indexed) '${index + 1}. $ja = $en',
      '',
      'Judge every sentence. Answer as JSON, with "problem" in at most 8 '
          'English words or empty:',
      '{"checks":[{"n":1,"problem":"","ok":true}]}',
    ].join('\n');
    final checks = decodeJsonObject(await ask(prompt))?['checks'];
    if (checks is! List) return null;
    final verdicts = <int, bool>{};
    for (final check in checks.whereType<Map<String, dynamic>>()) {
      final number = int.tryParse('${check['n']}');
      if (number == null) continue;
      verdicts[number - 1] =
          check['ok'] == true && (verdicts[number - 1] ?? true);
    }
    bool approved(int index) => verdicts[index] ?? false;

    final count = content.sentences.length;
    final sentences = [
      for (final (index, sentence) in content.sentences.indexed)
        if (approved(index)) sentence,
    ];
    if (sentences.length < LessonValidator.minSentences) return null;
    return PathLessonContent(
      sentences: sentences,
      dialogue:
          [
            for (var i = 0; i < content.dialogue.length; i++)
              approved(count + i),
          ].every((ok) => ok)
          ? content.dialogue
          : const [],
    );
  }
}
