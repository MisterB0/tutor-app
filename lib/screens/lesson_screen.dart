// ignore: deprecated_member_use
import 'dart:async';
import 'dart:math' as math;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../data/local_learning_store.dart';
import '../l10n/app_localizations.dart';
import '../path/curriculum.dart';
import '../path/lesson_builder.dart';
import '../path/path_models.dart';
import '../path/path_progress.dart';
import '../theme/app_theme.dart';
import '../util/haptics.dart';
import '../util/japanese_tts.dart';
import '../widgets/expressive_components.dart';

class LessonScreen extends StatefulWidget {
  const LessonScreen({
    required this.node,
    required this.curriculum,
    required this.store,
    required this.onBack,
    required this.onRecordActivity,
    super.key,
  });

  final PathNode node;
  final PathCurriculum curriculum;
  final LocalLearningStore store;
  final VoidCallback onBack;
  final VoidCallback onRecordActivity;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  late final List<PathExercise> _exercises = LessonBuilder.build(
    node: widget.node,
    words: widget.curriculum.wordsFor(widget.node),
    sentences: widget.curriculum.sentencesFor(widget.node),
    dialogue: widget.curriculum.dialogueFor(widget.node),
    knownWords: widget.curriculum.knownWordsBefore(widget.node),
    listeningAvailable: true,
  );

  int _currentIndex = 0;
  int _mistakes = 0;
  bool _completed = false;
  int _stars = 3;
  bool _showRomaji = true;

  int? _selectedChoiceIndex;
  bool _answeredCorrectly = false;
  final List<String> _selectedSentenceTiles = [];
  late List<String> _availableSentenceTiles = [];

  // Match exercise state
  String? _matchSelectedLeftWordId;
  final Set<String> _matchedPairWordIds = {};

  @override
  void initState() {
    super.initState();
    _initExerciseState();
  }

  void _initExerciseState() {
    _selectedChoiceIndex = null;
    _answeredCorrectly = false;
    _selectedSentenceTiles.clear();
    _matchSelectedLeftWordId = null;
    _matchedPairWordIds.clear();
    if (_exercises.isNotEmpty && _currentIndex < _exercises.length) {
      final ex = _exercises[_currentIndex];
      if (ex is PathSentenceExercise) {
        _availableSentenceTiles = List.of(ex.tiles);
      }
    }
  }

  String _toRomaji(String text) {
    const map = {
      'おはよう': 'ohayou',
      'こんにちは': 'konnichiwa',
      'こんばんは': 'konbanwa',
      'おやすみなさい': 'oyasuminasai',
      'さようなら': 'sayounara',
      'またね': 'matane',
      'ありがとう': 'arigatou',
      'どういたしまして': 'douitashimashite',
      'すみません': 'sumimasen',
      'ごめんなさい': 'gomennasai',
      'はい': 'hai',
      'いいえ': 'iie',
      'おげんきですか': 'ogenkidesu ka',
      'げんきです': 'genkidesu',
      'ひさしぶり': 'hisashiburi',
      'はじめまして': 'hajimemashite',
      'おねがいします': 'onegaishimasu',
      'どうぞ': 'douzo',
      'おつかれさまです': 'otsukaresamadesu',
      'いらっしゃいませ': 'irasshaimase',
      'ただいま': 'tadaima',
      'おかえりなさい': 'okaerinasai',
      'いただきます': 'itadakimasu',
      'ごちそうさまでした': 'gochisousamadeshita',
      'わたし': 'watashi',
      'あなた': 'anata',
      'なまえ': 'namae',
      'がくせい': 'gakusei',
      'せんせい': 'sensei',
      'ともだち': 'tomodachi',
      'にほん': 'nihon',
      'くに': 'kuni',
      'から': 'kara',
      'きました': 'kimashita',
      'こちら': 'kochira',
      'さん': 'san',
      'さい': 'sai',
      'しゅみ': 'shumi',
      'おんがく': 'ongaku',
      'えいが': 'eiga',
      'よむ': 'yomu',
      'きく': 'kiku',
      'にほんご': 'nihongo',
      'えいご': 'eigo',
      'はなします': 'hanashimasu',
      'すこし': 'sukoshi',
      'べんきょう': 'benkyou',
      'まいにち': 'mainichi',
    };
    final cleaned = text.replaceAll(RegExp(r'[。、！？!?.,]'), '').trim();
    if (map.containsKey(cleaned)) return map[cleaned]!;

    const charMap = {
      'あ': 'a', 'い': 'i', 'う': 'u', 'え': 'e', 'お': 'o',
      'か': 'ka', 'き': 'ki', 'く': 'ku', 'け': 'ke', 'こ': 'ko',
      'さ': 'sa', 'し': 'shi', 'す': 'su', 'せ': 'se', 'そ': 'so',
      'た': 'ta', 'ち': 'chi', 'つ': 'tsu', 'て': 'te', 'と': 'to',
      'な': 'na', 'に': 'ni', 'ぬ': 'nu', 'ね': 'ne', 'の': 'no',
      'は': 'ha', 'ひ': 'hi', 'ふ': 'fu', 'へ': 'he', 'ほ': 'ho',
      'ま': 'ma', 'み': 'mi', 'む': 'mu', 'め': 'me', 'も': 'mo',
      'や': 'ya', 'ゆ': 'yu', 'よ': 'yo',
      'ら': 'ra', 'り': 'ri', 'る': 'ru', 'れ': 're', 'ろ': 'ro',
      'わ': 'wa', 'を': 'wo', 'ん': 'n',
      'が': 'ga', 'ぎ': 'gi', 'ぐ': 'gu', 'げ': 'ge', 'ご': 'go',
      'ざ': 'za', 'じ': 'ji', 'ず': 'zu', 'ぜ': 'ze', 'ぞ': 'zo',
      'だ': 'da', 'ぢ': 'ji', 'づ': 'zu', 'で': 'de', 'ど': 'do',
      'ば': 'ba', 'び': 'bi', 'ぶ': 'bu', 'べ': 'be', 'ぼ': 'bo',
      'ぱ': 'pa', 'ぴ': 'pi', 'ぷ': 'pu', 'ぺ': 'pe', 'ぽ': 'po',
      'っ': '', ' ': ' ',
    };

    final buffer = StringBuffer();
    for (final rune in cleaned.runes) {
      final char = String.fromCharCode(rune);
      buffer.write(charMap[char] ?? char);
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;

    if (_completed) {
      return _buildCompletionScreen(context);
    }

    if (_exercises.isEmpty) {
      return Scaffold(
        backgroundColor: scheme.surface,
        appBar: AppBar(title: Text(widget.node.title)),
        body: Center(
          child: Text(context.l10n.t('No exercises available for this lesson.')),
        ),
      );
    }

    final exercise = _exercises[_currentIndex];

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: widget.onBack,
        ),
        title: Row(
          children: [
            Expanded(
              child: LinearProgressIndicator(
                value: (_currentIndex + 1) / _exercises.length,
                backgroundColor: scheme.surfaceContainerHighest,
                color: scheme.primary,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 12),
            InkWell(
              onTap: () {
                Haptics.tap();
                setState(() => _showRomaji = !_showRomaji);
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _showRomaji ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Romaji',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _showRomaji ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.node.title,
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  child: _buildExerciseContent(context, exercise),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _canProceed(exercise) ? () => _onNext() : null,
                style: expressivePrimaryButton(context),
                child: Text(
                  _currentIndex == _exercises.length - 1
                      ? context.l10n.t('Finish')
                      : context.l10n.t('Continue'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _canProceed(PathExercise exercise) {
    if (!exercise.graded) return true;
    if (_answeredCorrectly) return true;
    if (exercise is PathWordCardsExercise || exercise is PathDialogueExercise) return true;
    return false;
  }

  Widget _buildOptionTile({
    required BuildContext context,
    required String text,
    required int index,
    required int answerIndex,
    required VoidCallback onTap,
  }) {
    final reading = _showRomaji ? _toRomaji(text) : null;
    final isSelected = _selectedChoiceIndex == index;
    final isCorrect = index == answerIndex;
    final color = isSelected
        ? (isCorrect ? Colors.green.shade100 : Colors.red.shade100)
        : context.scheme.surfaceContainerHigh;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        width: double.infinity,
        child: ExpressiveTile(
          color: color,
          radius: BorderRadius.circular(18),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.scheme.onSurface,
                ),
              ),
              if (reading != null && reading.isNotEmpty && reading != text) ...[
                const SizedBox(height: 2),
                Text(
                  reading,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExerciseContent(BuildContext context, PathExercise exercise) {
    switch (exercise) {
      case PathWordCardsExercise(:final words):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.t('New Vocabulary'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            for (final word in words)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SizedBox(
                  width: double.infinity,
                  child: ExpressiveTile(
                    color: context.scheme.surfaceContainerHigh,
                    radius: BorderRadius.circular(16),
                    onTap: () => unawaited(JapaneseTts.instance.speak(word.writing)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(word.writing, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                                if (_showRomaji)
                                  Text(_toRomaji(word.writing), style: TextStyle(color: context.scheme.onSurfaceVariant, fontSize: 13, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                          Text(word.meaning, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                          const SizedBox(width: 8),
                          const Icon(Icons.volume_up),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      case PathMatchExercise(:final pairs):
        final unmatchedPairs = pairs.where((p) => !_matchedPairWordIds.contains(p.wordId)).toList();
        final isFinished = unmatchedPairs.isEmpty;
        if (isFinished && !_answeredCorrectly) {
          _answeredCorrectly = true;
        }
        final shuffledRight = List.of(pairs)..shuffle(math.Random(_currentIndex));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.t('Match the pairs'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final pair in pairs)
                        if (!_matchedPairWordIds.contains(pair.wordId))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: SizedBox(
                              height: 76,
                              width: double.infinity,
                              child: ExpressiveTile(
                                color: _matchSelectedLeftWordId == pair.wordId
                                    ? context.scheme.primaryContainer
                                    : context.scheme.surfaceContainerHigh,
                                radius: BorderRadius.circular(16),
                                onTap: () {
                                  Haptics.tap();
                                  setState(() => _matchSelectedLeftWordId = pair.wordId);
                                },
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(pair.left, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                                      if (_showRomaji)
                                        Text(_toRomaji(pair.left), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.scheme.onSurfaceVariant)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final pair in shuffledRight)
                        if (!_matchedPairWordIds.contains(pair.wordId))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: SizedBox(
                              height: 76,
                              width: double.infinity,
                              child: ExpressiveTile(
                                color: context.scheme.surfaceContainerHigh,
                                radius: BorderRadius.circular(16),
                                onTap: () {
                                  if (_matchSelectedLeftWordId == null) return;
                                  Haptics.tap();
                                  setState(() {
                                    if (_matchSelectedLeftWordId == pair.wordId) {
                                      _matchedPairWordIds.add(pair.wordId);
                                      _matchSelectedLeftWordId = null;
                                      if (_matchedPairWordIds.length == pairs.length) {
                                        _answeredCorrectly = true;
                                      }
                                    } else {
                                      Haptics.warning();
                                      _mistakes++;
                                      _matchSelectedLeftWordId = null;
                                    }
                                  });
                                },
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4),
                                    child: Text(
                                      pair.right,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      case PathChoiceExercise(:final prompt, :final options, :final answerIndex):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.t('Select the correct meaning'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 24),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(prompt, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
                  if (_showRomaji) ...[
                    const SizedBox(height: 6),
                    Text(_toRomaji(prompt), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: context.scheme.onSurfaceVariant)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 32),
            for (var i = 0; i < options.length; i++)
              _buildOptionTile(
                context: context,
                text: options[i],
                index: i,
                answerIndex: answerIndex,
                onTap: _answeredCorrectly
                    ? () {}
                    : () {
                        Haptics.tap();
                        setState(() {
                          _selectedChoiceIndex = i;
                          if (i == answerIndex) {
                            _answeredCorrectly = true;
                          } else {
                            _mistakes++;
                          }
                        });
                      },
              ),
          ],
        );
      case PathListenExercise(:final word, :final options, :final answerIndex):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.t('Listen and choose'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 32),
            Center(
              child: IconButton.filled(
                onPressed: () => unawaited(JapaneseTts.instance.speak(word.writing)),
                icon: const Icon(Icons.volume_up, size: 48),
                style: IconButton.styleFrom(
                  fixedSize: const Size(96, 96),
                  backgroundColor: context.scheme.primary,
                  foregroundColor: context.scheme.onPrimary,
                ),
              ),
            ),
            const SizedBox(height: 32),
            for (var i = 0; i < options.length; i++)
              _buildOptionTile(
                context: context,
                text: options[i],
                index: i,
                answerIndex: answerIndex,
                onTap: _answeredCorrectly
                    ? () {}
                    : () {
                        Haptics.tap();
                        setState(() {
                          _selectedChoiceIndex = i;
                          if (i == answerIndex) {
                            _answeredCorrectly = true;
                          } else {
                            _mistakes++;
                          }
                        });
                      },
              ),
          ],
        );
      case PathSentenceExercise(:final sentence, :final answer):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.t('Build the sentence'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(sentence.en, style: TextStyle(color: context.scheme.onSurfaceVariant, fontSize: 16)),
            if (_showRomaji) ...[
              const SizedBox(height: 4),
              Text(_toRomaji(sentence.ja), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: context.scheme.onSurface)),
            ],
            const SizedBox(height: 32),
            Container(
              padding: const EdgeInsets.all(16),
              constraints: const BoxConstraints(minHeight: 80),
              decoration: BoxDecoration(
                border: Border.all(color: context.scheme.outlineVariant),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tile in _selectedSentenceTiles)
                    ActionChip(
                      label: Text(tile),
                      onPressed: () {
                        Haptics.tap();
                        setState(() {
                          _selectedSentenceTiles.remove(tile);
                          _availableSentenceTiles.add(tile);
                        });
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tile in _availableSentenceTiles)
                  ActionChip(
                    label: Text(tile),
                    onPressed: () {
                      Haptics.tap();
                      setState(() {
                        _availableSentenceTiles.remove(tile);
                        _selectedSentenceTiles.add(tile);
                        if (_selectedSentenceTiles.length == answer.length) {
                          if (_selectedSentenceTiles.join(' ') == answer.join(' ')) {
                            _answeredCorrectly = true;
                          } else {
                            _mistakes++;
                          }
                        }
                      });
                    },
                  ),
              ],
            ),
          ],
        );
      case PathClozeExercise(:final display, :final options, :final answerIndex, :final sentence):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.t('Fill in the blank'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(sentence.en, style: TextStyle(color: context.scheme.onSurfaceVariant, fontSize: 16)),
            const SizedBox(height: 32),
            Center(
              child: Column(
                children: [
                  Text(display, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                  if (_showRomaji) ...[
                    const SizedBox(height: 4),
                    Text(_toRomaji(sentence.ja), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.scheme.onSurfaceVariant)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 32),
            for (var i = 0; i < options.length; i++)
              _buildOptionTile(
                context: context,
                text: options[i],
                index: i,
                answerIndex: answerIndex,
                onTap: _answeredCorrectly
                    ? () {}
                    : () {
                        Haptics.tap();
                        setState(() {
                          _selectedChoiceIndex = i;
                          if (i == answerIndex) {
                            _answeredCorrectly = true;
                          } else {
                            _mistakes++;
                          }
                        });
                      },
              ),
          ],
        );
      case PathDialogueExercise(:final lines):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.t('Dialogue Practice'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SizedBox(
                  width: double.infinity,
                  child: ExpressiveTile(
                    color: context.scheme.surfaceContainerHigh,
                    radius: BorderRadius.circular(16),
                    onTap: () => unawaited(JapaneseTts.instance.speak(line.ja)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${line.speaker}: ${line.ja}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          if (_showRomaji)
                            Text(_toRomaji(line.ja), style: TextStyle(color: context.scheme.onSurfaceVariant, fontSize: 13, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Text(line.en, style: TextStyle(color: context.scheme.onSurfaceVariant, fontSize: 14)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
    }
  }

  void _onNext() {
    Haptics.tap();
    if (_currentIndex < _exercises.length - 1) {
      setState(() {
        _currentIndex++;
        _initExerciseState();
      });
    } else {
      unawaited(_completeLesson());
    }
  }

  Future<void> _completeLesson() async {
    _stars = PathProgress.starsForMistakes(_mistakes);
    await widget.store.completePathLesson(
      lessonId: widget.node.id,
      stars: _stars,
    );
    final words = widget.curriculum.wordsFor(widget.node);
    if (words.isNotEmpty) {
      await widget.store.savePathFlashcardSet(
        title: 'Pfad: ${widget.node.title}',
        cards: [
          for (final word in words)
            {
              'front': word.writing,
              'back': word.meaning,
            }
        ],
      );
    }
    widget.onRecordActivity();
    if (mounted) {
      setState(() => _completed = true);
    }
  }

  Widget _buildCompletionScreen(BuildContext context) {
    final scheme = context.scheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.emoji_events, size: 80, color: Colors.amber),
              const SizedBox(height: 24),
              Text(
                context.l10n.t('Lesson Completed!'),
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 3; i++)
                    Icon(
                      i < _stars ? Icons.star : Icons.star_border,
                      size: 40,
                      color: Colors.amber,
                    ),
                ],
              ),
              const SizedBox(height: 48),
              FilledButton(
                onPressed: widget.onBack,
                style: expressivePrimaryButton(context),
                child: Text(context.l10n.t('Continue')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
