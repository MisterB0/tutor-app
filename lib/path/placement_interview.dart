import 'package:flutter/foundation.dart';

import '../ai/ai_json.dart';
import '../study/learning_language.dart';
import 'path_models.dart';
import 'path_order.dart';
import 'path_planner.dart';
import 'placement.dart';

/// Sends one request to the model. [onText] gets the whole text so far and
/// starts over when a request has to be repeated.
typedef AskInterviewer =
    Future<String> Function({
      required String systemPrompt,
      required String prompt,
      void Function(String text)? onText,
    });

enum InterviewPhase { asking, waiting, summarizing, finished, failed }

class InterviewMessage {
  const InterviewMessage({required this.fromLearner, required this.text});

  final bool fromLearner;
  final String text;
}

/// The placement as a conversation: the model asks, reacts to every answer and
/// adapts the next question.
///
/// The model never picks the starting unit. It only reports facts, such as
/// which check words the learner knew, and [resultFrom] turns those into a unit
/// with fixed rules. The check words come from the curriculum, so the right
/// answers are known.
class PlacementInterview extends ChangeNotifier {
  PlacementInterview({
    required this.curriculum,
    required this.language,
    required this.ask,
    this.learning = LearningLanguage.japanese,
  });

  final PathCurriculum curriculum;

  /// English name of the language the tutor speaks.
  final String language;
  final AskInterviewer ask;

  /// The language the learner is starting.
  final LearningLanguage learning;

  /// Answers after which the interview ends.
  static const int maxAnswers = 6;

  /// Answers after which the learner may end it early.
  static const int minAnswers = 2;

  final List<InterviewMessage> _messages = [];
  InterviewPhase _phase = InterviewPhase.asking;
  String _liveText = '';
  PlacementResult? _result;
  bool _finishing = false;
  bool _disposed = false;

  bool _arranging = false;

  /// The answers are read and the path is being put in order.
  bool get arranging => _arranging;

  List<InterviewMessage> get messages => List.unmodifiable(_messages);
  InterviewPhase get phase => _phase;

  /// The message being written right now.
  String get liveText => _liveText;
  PlacementResult? get result => _result;

  int get answers => _messages.where((message) => message.fromLearner).length;
  double get progress => _phase == InterviewPhase.finished
      ? 1
      : (answers / (maxAnswers + 1)).clamp(0, 1).toDouble();
  bool get canFinish =>
      _phase == InterviewPhase.waiting && answers >= minAnswers;

  Future<void> start() => _askNext();

  Future<void> answer(String text) async {
    final cleaned = _oneLine(text, 400);
    if (_phase != InterviewPhase.waiting || cleaned.isEmpty) return;
    _messages.add(InterviewMessage(fromLearner: true, text: cleaned));
    await (answers >= maxAnswers ? _summarize() : _askNext());
  }

  /// Ends the interview with what is known so far.
  Future<void> finish() async {
    if (canFinish) await _summarize();
  }

  /// Repeats the step that failed. No answer is lost.
  Future<void> retry() async {
    if (_phase != InterviewPhase.failed) return;
    await (_finishing ? _summarize() : _askNext());
  }

  Future<void> _askNext() async {
    _set(InterviewPhase.asking);
    try {
      final reply = _clean(
        await ask(
          systemPrompt: _systemPrompt,
          prompt: '$_transcript\nYour next message: $_answerFirst$_instruction',
          onText: (text) {
            _liveText = _clean(text);
            _notify();
          },
        ),
      );
      if (reply.isEmpty) throw const FormatException('Empty question');
      _messages.add(InterviewMessage(fromLearner: false, text: reply));
      _set(InterviewPhase.waiting);
    } catch (error) {
      debugPrint('[placement] question failed: $error');
      _set(InterviewPhase.failed);
    }
  }

  Future<void> _summarize() async {
    _finishing = true;
    _set(InterviewPhase.summarizing);
    try {
      final prompt = '$_transcript\n$_summaryRequest';
      Future<Map<String, dynamic>?> request(String text) async =>
          decodeJsonObject(
            await ask(systemPrompt: _summarySystemPrompt, prompt: text),
          );
      final json =
          await request(prompt) ?? await request('$prompt$jsonRepairSuffix');
      if (json == null) throw const FormatException('No summary');
      final result = resultFrom(
        curriculum,
        json,
        answers: {
          for (final check in checksFor(curriculum))
            check.word.writing: ?_answerTo(check.word),
        },
        said: _said,
      );
      _result = result.withOrder(await _arrange(result));
      _set(InterviewPhase.finished);
    } catch (error) {
      debugPrint('[placement] summary failed: $error');
      _set(InterviewPhase.failed);
    }
  }

  /// Part of the conversation, so the path is right when it is first shown.
  /// Without an answer the fixed rules order it.
  Future<List<String>> _arrange(PlacementResult result) async {
    if (result.wish.isEmpty &&
        result.interests.isEmpty &&
        result.notes.isEmpty) {
      return const [];
    }
    _arranging = true;
    _notify();
    try {
      final reply = await ask(
        systemPrompt: PathPlanner.systemPrompt,
        prompt: PathPlanner.prompt(
          curriculum,
          learning: learning,
          goal: result.wish,
          interests: result.interests,
          notes: result.notes,
        ),
      );
      return PathPlanner.parse(reply, curriculum) ?? const [];
    } catch (error) {
      debugPrint('[placement] ordering failed: $error');
      return const [];
    } finally {
      _arranging = false;
    }
  }

  /// Turns the reported facts into a starting point. Anything missing or
  /// unknown counts as not known, so a bad summary starts too early rather than
  /// too late.
  ///
  /// [answers] are the replies to the check words by word, [said] is what the
  /// learner wrote otherwise.
  static PlacementResult resultFrom(
    PathCurriculum curriculum,
    Map<String, dynamic> json, {
    Map<String, String> answers = const {},
    String said = '',
  }) {
    final rawKnown = json['known_words'];
    final reported = {
      if (rawKnown is List)
        for (final word in rawKnown) '$word'.trim().toLowerCase(),
    };
    // Whoever knows a word of a later unit does not start in an earlier one.
    var vocabularyUpTo = 0;
    var anyWrong = false;
    for (final (:unit, :word) in checksFor(curriculum)) {
      final answer = answers[word.writing]?.trim().toLowerCase();
      // Only how it sounds: they can read it, but whether they know the
      // meaning stays open. That is neither right nor wrong.
      if (word.reading != word.writing &&
          answer == word.reading.toLowerCase()) {
        continue;
      }
      // Small models also name the word by its reading.
      if (reported.contains(word.writing.toLowerCase()) ||
          reported.contains(word.reading.toLowerCase())) {
        vocabularyUpTo = unit.order;
      } else if (answer != null) {
        anyWrong = true;
      }
    }
    String fact(String key) => '${json[key] ?? ''}'.trim().toLowerCase();
    final advanced = fact('level') == 'advanced';
    // What the learner says about their level counts too. The check words can
    // be missing, when the chat ended early. A wrong answer limits the claim,
    // but nobody who knows the language is sent back to the greetings.
    final basics = basicUnits(curriculum);
    final claimed = switch (fact('level')) {
      'advanced' when !anyWrong =>
        Placement.selfOrder(
              PlacementLevel.advanced,
              Placement.hasKana(curriculum),
            ) -
            1,
      'advanced' || 'some' => basics,
      _ => 0,
    };
    final knownUpTo = claimed > vocabularyUpTo ? claimed : vocabularyUpTo;
    bool knowsAll(String script) =>
        fact(script) == 'all' || advanced && fact(script) != 'some';

    bool isKnown(PathUnit unit) {
      final kana = unit.nodes.where((node) => node.isKana).firstOrNull;
      return kana == null
          ? unit.order <= knownUpTo
          : knowsAll(kana.kanaScript ?? 'hiragana');
    }

    final start = curriculum.units.firstWhere(
      (unit) => !isKnown(unit),
      orElse: () => curriculum.units.last,
    );
    final rawInterests = json['interests'];
    final interests = <String>{
      if (rawInterests is List)
        for (final interest in rawInterests)
          // Interests are stored as one comma separated setting.
          _oneLine('$interest'.replaceAll(',', ' '), 30),
    }..remove('');
    String text(String key, int length) => switch (json[key]) {
      final String value => _oneLine(value, length),
      final List<dynamic> values => _oneLine(values.join(', '), length),
      _ => '',
    };
    final struggles = text('difficulties', 120);
    final style = text('learning_style', 80);
    return PlacementResult(
      startUnit: start,
      level: Placement.levelForOrder(
        start.order,
        kana: Placement.hasKana(curriculum),
      ),
      interests: List.unmodifiable(interests.take(5)),
      correct: 0,
      total: 0,
      goal: text('goal', 100),
      said: _oneLine(said, 300),
      notes: [
        if (struggles.isNotEmpty) 'Finds difficult: $struggles',
        if (style.isNotEmpty) 'Learns best with: $style',
      ].join('. '),
    );
  }

  /// The words the interview asks about, from easy to hard. In the Japanese
  /// course every second core unit has one and the shorter topic units after
  /// them are not tested. The other courses have short units only, so every
  /// third one is asked about.
  static List<({PathUnit unit, PathWord word})> checksFor(
    PathCurriculum curriculum,
  ) {
    final kana = Placement.hasKana(curriculum);
    final all = [
      for (final unit
          in kana
              ? curriculum.units
              : curriculum.units.take(Placement.testedUnits))
        if (unit.nodes.where((node) => node.isLesson).length >= (kana ? 4 : 1))
          if (unit.nodes.firstWhere((node) => node.isLesson).lesson
              case final lesson? when lesson.words.isNotEmpty)
          (unit: unit, word: lesson.words.first),
    ];
    final step = kana ? 2 : 3;
    return [for (var index = 1; index < all.length; index += step) all[index]];
  }

  String get _systemPrompt =>
      '''You are Tutor, a warm ${learning.englishName} teacher meeting a new learner. You chat in $language to find out where the learner should start.

Rules:
- Write in $language, informally, like to a friend.
- If the learner asked something, answer that first in one sentence.
- Then react to what they said, and ask exactly one question.
- At most three short sentences in total. No lists, no markdown, no romanization.
- Never ask a question again that you have already asked.
- Never name a level or a lesson. The app decides that later.

Facts: $_facts''';

  String get _facts => switch (learning) {
    LearningLanguage.japanese =>
      'There are 46 basic hiragana and 46 basic katakana, 92 characters together. The app teaches both step by step and has many example sentences.',
    LearningLanguage.korean =>
      'Korean is written in Hangul, which has 40 letters. The app has a Hangul trainer and short lessons with example sentences.',
    _ => 'The app teaches short lessons step by step with example sentences.',
  };

  String get _scriptQuestion => switch (learning) {
    LearningLanguage.japanese =>
      'Ask what they already know, and whether they can read hiragana and '
          'katakana completely.',
    LearningLanguage.korean =>
      'Ask what they already know, and whether they can read Hangul.',
    _ => 'Ask what they already know and how they learned it.',
  };

  /// The step's instruction alone would let a small model pass over a question.
  String get _answerFirst {
    final last = _messages.lastOrNull;
    return last != null && last.fromLearner && last.text.contains('?')
        ? 'First answer the question the learner just asked in one short '
              'sentence. Then: '
        : '';
  }

  /// What to do after 0, 1, 2 … answers. The app picks the check words, so it
  /// knows the right answers and the questions get harder in a fixed way.
  String get _instruction {
    final checks = checksFor(curriculum);
    String ask(int index, String otherwise) {
      final check = checks.elementAtOrNull(index);
      if (check == null) return otherwise;
      return 'Ask what the ${learning.englishName} word ${check.word.writing} '
          'means in $language, without giving away the meaning. Only if the '
          'learner said they know no ${learning.englishName} at all, skip the '
          'word and instead: $otherwise Ask one question, never both.';
    }

    String judge(int index) {
      final check = checks.elementAtOrNull(index);
      if (check == null || _answerTo(check.word) == null) return '';
      return 'You just asked about ${check.word.writing}. It means '
          '"${check.word.meaning}". Say kindly whether the answer was right and '
          'give the meaning. Repeating how it sounds is not the meaning. ';
    }

    return switch (answers) {
      0 =>
        'Greet the learner and ask why they want to learn '
            '${learning.englishName}.',
      1 => _scriptQuestion,
      2 => ask(0, 'Ask what they look forward to most.'),
      3 => judge(0) + ask(1, 'Ask what they expect to be hard.'),
      4 => judge(1) + ask(2, 'Ask how they like to learn.'),
      _ =>
        '${judge(2)}Ask which topics they would enjoy in lessons, such as '
            'food, travel, games or work.',
    };
  }

  /// What the learner said when the tutor asked about [word], or null when it
  /// was never asked.
  String? _answerTo(PathWord word) {
    for (var index = 1; index < _messages.length; index++) {
      final question = _messages[index - 1];
      if (_messages[index].fromLearner &&
          !question.fromLearner &&
          question.text.contains(word.writing) &&
          question.text.contains('?')) {
        return _messages[index].text;
      }
    }
    return null;
  }

  /// The learner's messages without the answers to check words.
  String get _said => [
    for (final (index, message) in _messages.indexed)
      if (message.fromLearner &&
          !checksFor(curriculum).any(
            (check) =>
                index > 0 &&
                _messages[index - 1].text.contains(check.word.writing),
          ))
        message.text,
  ].join('; ');

  String get _transcript => _messages.isEmpty
      ? 'The conversation starts now.'
      : [
          'Conversation so far:',
          for (final message in _messages)
            '${message.fromLearner ? 'Learner' : 'Tutor'}: ${message.text}',
          '',
        ].join('\n');

  static const _summarySystemPrompt =
      'You extract facts from a conversation. You answer with exactly one JSON '
      'object and nothing else. You never guess: what was not said is unknown.';

  List<String> get _checkAnswers => [
    for (final check in checksFor(curriculum))
      if (_answerTo(check.word) case final answer?)
        '- ${check.word.writing} means "${check.word.meaning}". '
            'The learner answered: "$answer"',
  ];

  String get _summaryRequest =>
      '''Check questions:
${_checkAnswers.isEmpty ? 'none' : _checkAnswers.join('\n')}

Summarise the learner as JSON with this structure:
{${learning.isJapanese ? '"hiragana":"none|some|all","katakana":"none|some|all",' : ''}"level":"none|some|advanced","known_words":[],"goal":"","interests":[""],"difficulties":"","learning_style":""}

${learning.isJapanese ? '- "hiragana" and "katakana": "all" if the learner said they can read or know that script, "some" if only partly, otherwise "none".\n' : ''}- "level": what the learner says about themselves. "none" if they are new, "some" if they learned for a while, "advanced" if they say they are already far along.
- "known_words": the words from the check questions whose answer gives the right meaning, copied exactly as written there. An answer like "no idea" or only the pronunciation is wrong. Empty if there are none.
- "goal", "difficulties", "learning_style": a few English words from what the learner said, or "". The goal is why they learn, such as a trip.
- "interests": up to 5 topics in English, one or two words each. Only what the learner said, not the examples of the tutor.''';

  static String _oneLine(String text, int length) {
    final line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return line.length <= length ? line : line.substring(0, length).trim();
  }

  /// Small models sometimes add their role or markdown.
  static String _clean(String text) => text
      .replaceAll(RegExp(r'[*_#`]+'), '')
      .trimLeft()
      .replaceFirst(RegExp(r'^Tutor:\s*'), '')
      .trim();

  void _set(InterviewPhase phase) {
    _phase = phase;
    _liveText = '';
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
