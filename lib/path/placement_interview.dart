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

/// Translates a text of the app, with `{name}` placeholders.
typedef Translate = String Function(String key, [Map<String, Object?> args]);

String _untranslated(String key, [Map<String, Object?> args = const {}]) =>
    args.entries.fold(
      key,
      (text, entry) => text.replaceAll('{${entry.key}}', '${entry.value}'),
    );

/// The placement as a conversation: the model greets, reacts and asks about the
/// learner.
///
/// What decides the starting unit the app asks itself, with fixed sentences and
/// buttons: what the learner can read and what the check words mean. A small
/// model garbles such questions and misreads the answers. The model never picks
/// the unit; [resultFrom] does that with fixed rules.
class PlacementInterview extends ChangeNotifier {
  PlacementInterview({
    required this.curriculum,
    required this.language,
    required this.ask,
    this.learning = LearningLanguage.japanese,
    this.translate = _untranslated,
  });

  /// For the fixed questions, in the language of the app.
  final Translate translate;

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

  /// Which button answered the question about what the learner knows.
  int _known = 0;

  /// The chosen meaning by check word, and the words chosen rightly.
  final Map<String, String> _checkAnswers = {};
  final Set<String> _rightWords = {};

  List<String> _choices = const [];

  /// The buttons that answer the current question, empty for a free answer.
  List<String> get choices =>
      _phase == InterviewPhase.waiting ? _choices : const [];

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
    _record(cleaned);
    _messages.add(InterviewMessage(fromLearner: true, text: cleaned));
    _choices = const [];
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
      final verdict = _verdict;
      final check = _currentCheck;
      if (check != null) {
        // No model needed: the app knows the word and its meaning.
        _say(
          [
            ?verdict,
            translate('Do you know what “{word}” means?', {
              'word': check.word.writing,
            }),
          ].join('\n\n'),
          _meanings(check.word),
        );
        return;
      }
      final before = verdict == null ? '' : '$verdict\n\n';
      final reply = _clean(
        await ask(
          systemPrompt: _systemPrompt,
          prompt: '$_transcript\nYour next message: $_answerFirst$_instruction',
          onText: (text) {
            _liveText = '$before${_clean(text)}';
            _notify();
          },
        ),
      );
      if (reply.isEmpty) throw const FormatException('Empty question');
      if (answers == 1) {
        _say('$reply\n\n${translate(_readingQuestion)}', [
          for (final choice in _readingChoices) translate(choice),
        ]);
      } else {
        _say('$before$reply');
      }
    } catch (error) {
      debugPrint('[placement] question failed: $error');
      _set(InterviewPhase.failed);
    }
  }

  void _say(String text, [List<String> choices = const []]) {
    _messages.add(InterviewMessage(fromLearner: false, text: text));
    _choices = choices;
    _set(InterviewPhase.waiting);
  }

  /// Notes what a tapped button means, before the answer is added.
  void _record(String text) {
    final index = _choices.indexOf(text);
    if (index < 0) return;
    if (answers == 1) {
      _known = index;
      return;
    }
    final check = _currentCheck;
    if (check == null) return;
    _checkAnswers[check.word.writing] = text;
    if (text == check.word.meaning) _rightWords.add(check.word.writing);
  }

  /// Short courses have more check words than the chat has room for; the
  /// question about topics has to stay.
  Iterable<({PathUnit unit, PathWord word})> get _asked =>
      checksFor(curriculum).take(3);

  /// The word to ask about now. Whoever knows nothing yet is not tested.
  ({PathUnit unit, PathWord word})? get _currentCheck =>
      _known == 0 || answers < 2 ? null : _asked.elementAtOrNull(answers - 2);

  /// The answer to the check word asked last, as the app tells it.
  String? get _verdict {
    if (_known == 0 || answers < 3) return null;
    final word = _asked.elementAtOrNull(answers - 3)?.word;
    if (word == null) return null;
    return _rightWords.contains(word.writing)
        ? translate('Right!')
        : translate('“{word}” means “{meaning}”.', {
            'word': word.writing,
            'meaning': word.meaning,
          });
  }

  /// The meaning of [word] among two others, and a way to pass.
  List<String> _meanings(PathWord word) {
    final others = {
      for (final other in curriculum.allWords) other.meaning,
    }.toList()..remove(word.meaning);
    final seed = word.writing.runes.fold(0, (sum, rune) => sum + rune);
    return [
      for (final step in [1, 2]) others[(seed + step * 37) % others.length],
    ]..insert(seed % 3, word.meaning)..add(translate('I don’t know'));
  }

  String get _readingQuestion => switch (learning) {
    LearningLanguage.japanese => 'Can you already read Hiragana and Katakana?',
    LearningLanguage.korean => 'Can you already read Hangul?',
    _ => 'How much do you know already?',
  };

  /// From knowing nothing to knowing most.
  List<String> get _readingChoices => switch (learning) {
    LearningLanguage.japanese => const [
      'Nothing yet',
      'A few words, but no script',
      'I can read Hiragana',
      'I can read Hiragana and Katakana',
    ],
    LearningLanguage.korean => const [
      'Nothing yet',
      'A few words, but no Hangul',
      'I can read Hangul',
    ],
    _ => const ['Nothing yet', 'A little', 'Quite a lot'],
  };

  /// What the tapped button says about the learner.
  /// Being able to read a script says nothing about words; there the check
  /// words decide.
  Map<String, String> get _knownFacts => {
    'level': learning.isJapanese || learning == LearningLanguage.korean
        ? 'none'
        : const ['none', 'some', 'advanced'][_known],
    if (learning.isJapanese) ...{
      'hiragana': _known >= 2 ? 'all' : 'none',
      'katakana': _known >= 3 ? 'all' : 'none',
    },
  };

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
        {...json, ..._knownFacts, 'known_words': _rightWords.toList()},
        answers: _checkAnswers,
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

  /// The step's instruction alone would let a small model pass over a question.
  String get _answerFirst {
    final last = _messages.lastOrNull;
    return answers > 1 &&
            last != null &&
            last.fromLearner &&
            last.text.contains('?')
        ? 'First answer the question the learner just asked in one short '
              'sentence. Then: '
        : '';
  }

  /// What the model says after 0, 1, 2 … answers. The last question is the one
  /// about topics.
  String get _instruction => switch (answers) {
    0 =>
      'Greet the learner and ask why they want to learn '
          '${learning.englishName}.',
    1 =>
      'React warmly to what they said in one short sentence. Do not ask '
          'anything.',
    2 => 'Ask what they look forward to most.',
    3 => 'Ask what they expect to be hard.',
    4 => 'Ask how they like to learn.',
    _ =>
      'Ask which topics they would enjoy in lessons, such as food, travel, '
          'games or work.',
  };

  /// What the learner wrote in their own words, without the tapped buttons.
  String get _said {
    final buttons = {
      for (final choice in _readingChoices) translate(choice),
    };
    return [
      for (final (index, message) in _messages.indexed)
        if (message.fromLearner &&
            !buttons.contains(message.text) &&
            !checksFor(curriculum).any(
              (check) =>
                  index > 0 &&
                  _messages[index - 1].text.contains(check.word.writing),
            ))
          message.text,
    ].join('; ');
  }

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

  String get _summaryRequest =>
      '''Summarise the learner as JSON with this structure:
{"goal":"","interests":[""],"difficulties":"","learning_style":""}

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
