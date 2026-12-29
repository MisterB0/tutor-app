// ignore: deprecated_member_use
import 'dart:async';
import 'dart:math' as math;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../data/local_learning_store.dart';
import '../kana/romaji.dart';
import '../l10n/app_localizations.dart';
import '../path/curriculum.dart';
import '../path/lesson_builder.dart';
import '../path/path_mastery.dart';
import '../path/path_models.dart';
import '../path/path_pace.dart';
import '../path/path_progress.dart';
import '../path/path_settings.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/answer_sound.dart';
import '../util/haptics.dart';
import '../study/learning_language.dart';
import '../util/japanese_tts.dart';
import '../widgets/expressive_components.dart';
import '../widgets/feedback_bar.dart';
import '../widgets/page_morph.dart';
import '../widgets/practice_frame.dart';
import '../path/furigana.dart';
import '../study/progress.dart';
import '../widgets/edge_bleed.dart';
import '../widgets/japanese_text.dart';
import '../widgets/quiz_widgets.dart';
import '../widgets/speak_back_button.dart';
import '../widgets/result_view.dart';
import '../widgets/tight_space.dart';
import '../widgets/xp_earned_card.dart';

class LessonScreen extends StatefulWidget {
  const LessonScreen({
    required this.node,
    required this.curriculum,
    required this.store,
    required this.onBack,
    required this.onRecordActivity,
    this.attemptCount = 0,
    this.wordStats = const {},
    this.progress,
    super.key,
  });

  final PathNode node;
  final PathCurriculum curriculum;
  final LocalLearningStore store;
  final VoidCallback onBack;
  final VoidCallback onRecordActivity;

  /// Number of earlier attempts at this lesson. Used to vary the exercise
  /// shuffle while keeping one attempt deterministic.
  final int attemptCount;

  /// Word mastery snapshot used to prioritise weak words in the exercises.
  final Map<String, PathWordStat> wordStats;

  /// Stored row of this lesson. Its checked AI sentences, if any, replace the
  /// fixed ones.
  final PathLessonProgress? progress;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  late PathNode _activeNode;
  late Map<String, PathWordStat> _activeWordStats;
  late int _attemptCount;
  PathLessonProgress? _progressRow;
  late List<PathExercise> _exercises;
  final List<PathExercise> _repeatQueue = [];
  late DateTime _startTime = DateTime.now();
  Duration _elapsedTime = Duration.zero;

  final Set<String> _missedWordIds = {};
  List<PathWord> _missedWords = const [];
  PathSnapshot? _completionSnapshot;

  int _currentIndex = 0;
  int _firstAttemptMistakes = 0;
  int _totalMistakes = 0;
  bool _completed = false;
  bool _saving = false;
  int _stars = 3;
  bool _showRomaji = true;
  bool _romajiToggled = false;
  Future<void> _romajiSaveQueue = Future<void>.value();
  bool _closeDialogOpen = false;

  /// Listening or speaking exercises left out for a while ("not now").
  final Set<PathExerciseKind> _paused = {};

  static const _pauseLength = Duration(minutes: 30);

  static String _pauseKey(PathExerciseKind kind) =>
      'path_${kind.name}_paused_until';

  int? _selectedChoiceIndex;
  bool _answered = false;
  bool _answeredCorrectly = false;
  bool _isRepeatRun = false;

  /// Where the repeats at the end begin, once they run.
  int? _repeatStart;

  final List<String> _selectedSentenceTiles = [];
  List<String> _availableSentenceTiles = [];

  // Match exercise state
  String? _matchSelectedLeftWordId;
  final Set<String> _matchedPairWordIds = {};
  List<PathMatchPair> _shuffledMatchPairs = const [];

  @override
  void initState() {
    super.initState();
    _activeNode = widget.node;
    _activeWordStats = widget.wordStats;
    _attemptCount = widget.attemptCount;
    _progressRow = widget.progress;
    _exercises = _buildExercises();
    _loadPreferences();
    _restoreSession();
    _initExerciseState();
  }

  List<PathExercise> _buildExercises() {
    final content = widget.curriculum.contentFor(_activeNode, _progressRow);
    return LessonBuilder.build(
      node: _activeNode,
      words: widget.curriculum.wordsFor(_activeNode),
      sentences: content.sentences,
      dialogue: content.dialogue,
      drills: widget.curriculum.drillsFor(_activeNode),
      knownWords: widget.curriculum.distractorWordsFor(_activeNode),
      listeningAvailable: !_paused.contains(PathExerciseKind.listen),
      speakingAvailable: !_paused.contains(PathExerciseKind.speak),
      attemptCount: _attemptCount,
      wordStats: _activeWordStats,
    );
  }

  /// Whether [exercise] shows text the model wrote, which can be reported.
  bool _isGenerated(PathExercise exercise) => switch (exercise) {
    PathClozeExercise(grammar: true) => false,
    PathSentenceExercise(:final sentence) ||
    PathClozeExercise(:final sentence) =>
      !widget.curriculum
          .sentencesFor(_activeNode)
          .any((fixed) => fixed.ja == sentence.ja),
    PathSpeakExercise(:final text) =>
      exercise.id.endsWith('_sentence') &&
          !widget.curriculum
              .sentencesFor(_activeNode)
              .any((fixed) => fixed.ja == text),
    PathDialogueExercise(:final lines) => !identical(
      lines,
      widget.curriculum.dialogueFor(_activeNode),
    ),
    _ => false,
  };

  /// Drops the generated text of this lesson for good. Finished steps stay as
  /// they are; the current one and everything after it use the fixed text.
  void _reportGenerated() {
    final current = _currentExercise;
    if (_saving || current == null || !_isGenerated(current)) return;
    Haptics.tap();
    unawaited(widget.store.flagPathLesson(_activeNode.id));
    var stepGone = false;
    setState(() {
      _progressRow = null;
      final fixed = {
        for (final exercise in _buildExercises()) exercise.id: exercise,
      };
      PathExercise? swap(PathExercise exercise) =>
          _isGenerated(exercise) ? fixed[exercise.id] : exercise;

      // A mistake in a faulty sentence is not the learner's mistake.
      final queued = _repeatQueue.length;
      _repeatQueue.removeWhere((exercise) => exercise.id == current.id);
      if (_repeatQueue.length < queued) {
        _firstAttemptMistakes--;
        _totalMistakes--;
      }
      final repeats = [for (final exercise in _repeatQueue) ?swap(exercise)];
      _repeatQueue
        ..clear()
        ..addAll(repeats);
      _exercises = [
        ..._exercises.take(_currentIndex),
        for (final exercise in _exercises.skip(_currentIndex)) ?swap(exercise),
      ];
      if (_currentIndex >= _exercises.length) {
        stepGone = true;
        _currentIndex = _exercises.length - 1;
      }
      _initExerciseState();
    });
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            context.l10n.t('Thanks. This lesson now uses the standard text.'),
          ),
        ),
      );
    if (stepGone) _onNext();
  }

  /// Restores a saved in-flight session so the Continue card resumes at the
  /// exercise where the learner left off.
  Future<void> _restoreSession() async {
    try {
      await _loadPauses();
      final saved = await widget.store.getPathSession(_activeNode.id);
      if (!mounted || saved == null || _completed || _answered) return;
      final savedAttempt = (saved['attemptCount'] as num?)?.toInt();
      if (savedAttempt != null && savedAttempt != _attemptCount) {
        _attemptCount = savedAttempt;
        _exercises = _buildExercises();
      }
      var index = (saved['currentIndex'] as num?)?.toInt() ?? 0;
      List<String> ids(String key) => [
        for (final id in saved[key] as List<dynamic>? ?? const []) '$id',
      ];
      final repeats = [
        for (final id in ids('repeats'))
          ?_exercises.where((exercise) => exercise.id == id).firstOrNull,
      ];
      // In the round of repeats at the end, the place there counts.
      final repeatStart = (saved['repeatStart'] as num?)?.toInt();
      final place = repeatStart == null ? -1 : index - repeatStart;
      final repeating = place >= 0 && place < repeats.length;
      final savedExerciseId = saved['exerciseId'] as String?;
      if (repeating) {
        index = _exercises.length + place;
      } else if (savedExerciseId != null) {
        final match = _exercises.indexWhere(
          (exercise) => exercise.id == savedExerciseId,
        );
        if (match >= 0) index = match;
      }
      if (index < 0 || !repeating && index >= _exercises.length) return;
      setState(() {
        _firstAttemptMistakes = (saved['mistakes'] as num?)?.toInt() ?? 0;
        _totalMistakes = (saved['totalMistakes'] as num?)?.toInt() ?? 0;
        _missedWordIds.addAll(ids('missedWords'));
        if (repeating) {
          _repeatStart = _exercises.length;
          _exercises = [..._exercises, ...repeats];
          _isRepeatRun = true;
        } else {
          _repeatQueue.addAll(repeats);
        }
        _currentIndex = index;
        _initExerciseState();
      });
    } catch (_) {
      // A missing or corrupt session simply starts the lesson from the top.
    }
  }

  Future<void> _loadPauses() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final kind in [PathExerciseKind.listen, PathExerciseKind.speak]) {
      final until = await widget.store.getSetting(_pauseKey(kind));
      if ((int.tryParse(until ?? '') ?? 0) > now) _paused.add(kind);
    }
    if (_paused.isEmpty || !mounted || _currentIndex > 0 || _answered) return;
    setState(() => _exercises = _buildExercises());
  }

  /// Leaves every exercise of [kind] out, here and in lessons of the next half
  /// hour.
  void _pause(PathExerciseKind kind) {
    if (_saving) return;
    Haptics.tap();
    _paused.add(kind);
    final until = DateTime.now().add(_pauseLength).millisecondsSinceEpoch;
    unawaited(widget.store.setSetting(_pauseKey(kind), '$until'));
    var stepGone = false;
    setState(() {
      _repeatQueue.removeWhere((exercise) => exercise.kind == kind);
      _exercises = [
        ..._exercises.take(_currentIndex),
        ..._exercises
            .skip(_currentIndex)
            .where((exercise) => exercise.kind != kind),
      ];
      if (_currentIndex >= _exercises.length) {
        stepGone = true;
        _currentIndex = _exercises.length - 1;
      } else {
        _initExerciseState();
      }
    });
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            context.l10n.t(
              kind == PathExerciseKind.listen
                  ? 'No listening exercises for 30 minutes.'
                  : 'No speaking exercises for 30 minutes.',
            ),
          ),
        ),
      );
    if (stepGone) {
      _onNext();
    } else {
      unawaited(_saveSession());
    }
  }

  Future<void> _saveSession() async {
    if (_completed || _saving || _exercises.isEmpty) return;
    final exercise = _currentExercise;
    try {
      await widget.store.savePathSession(_activeNode.id, {
        'currentIndex': _currentIndex,
        'step': _currentIndex + 1,
        'total': _exercises.length,
        'exerciseId': exercise?.id,
        'attemptCount': _attemptCount,
        // Without these a lesson continued later would forget its mistakes.
        'mistakes': _firstAttemptMistakes,
        'totalMistakes': _totalMistakes,
        'missedWords': _missedWordIds.toList(),
        'repeats': [
          for (final repeat
              in _repeatStart == null
                  ? _repeatQueue
                  : _exercises.skip(_repeatStart!))
            repeat.id,
        ],
        'repeatStart': _repeatStart,
      });
    } catch (_) {
      // Session persistence is best-effort.
    }
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await widget.store.loadPathPreferences();
      if (mounted) setState(() => Furigana.enabled = prefs.showKanji);
      // A quick tap on the Romaji chip wins over the stored value.
      if (mounted && !_romajiToggled) {
        setState(() => _showRomaji = prefs.showRomaji);
      }
    } catch (_) {
      // Keep the default; a missing preference is not fatal for the lesson.
    }
  }

  void _toggleRomaji() {
    Haptics.tap();
    _romajiToggled = true;
    final newSetting = !_showRomaji;
    setState(() => _showRomaji = newSetting);
    // Serialize saves so rapid taps cannot overwrite the newest value with an
    // older read-modify-write result.
    _romajiSaveQueue = _romajiSaveQueue.then((_) async {
      try {
        final prefs = await widget.store.loadPathPreferences();
        await widget.store.savePathPreferences(
          prefs.copyWith(showRomaji: newSetting),
        );
      } catch (_) {
        // Preference persistence is best-effort.
      }
    });
  }

  void _toggleKanji() {
    Haptics.tap();
    final enabled = !Furigana.enabled;
    setState(() => Furigana.enabled = enabled);
    // Queued behind the Romaji saves, as both rewrite the preferences.
    _romajiSaveQueue = _romajiSaveQueue.then((_) async {
      try {
        final prefs = await widget.store.loadPathPreferences();
        await widget.store.savePathPreferences(
          prefs.copyWith(showKanji: enabled),
        );
      } catch (_) {
        // Preference persistence is best-effort.
      }
    });
  }

  void _initExerciseState() {
    _selectedChoiceIndex = null;
    _answered = false;
    _answeredCorrectly = false;
    _selectedSentenceTiles.clear();
    _matchSelectedLeftWordId = null;
    _matchedPairWordIds.clear();
    _shuffledMatchPairs = const [];
    _availableSentenceTiles = [];

    final ex = _currentExercise;
    if (ex is PathSentenceExercise) {
      _availableSentenceTiles = List.of(ex.tiles);
    } else if (ex is PathMatchExercise) {
      _shuffledMatchPairs = List.of(ex.pairs)
        ..shuffle(math.Random(ex.id.hashCode));
    } else if (ex is PathWordCardsExercise && ex.words.length == 1) {
      unawaited(JapaneseTts.instance.speak(ex.words.first.writing));
    } else if (ex is PathListenExercise) {
      // The question is the sound, so it plays without a tap.
      unawaited(JapaneseTts.instance.speak(ex.word.writing));
    }
  }

  PathExercise? get _currentExercise {
    if (_exercises.isEmpty) return null;
    if (_currentIndex < _exercises.length) {
      return _exercises[_currentIndex];
    }
    return null;
  }

  @visibleForTesting
  (int, int) get debugPlace => (_currentIndex, _exercises.length);

  double get _progress {
    final total = _exercises.length + (_isRepeatRun ? 0 : _repeatQueue.length);
    if (total == 0) return 1.0;
    return (_currentIndex / total).clamp(0.0, 1.0);
  }

  /// True when the next tap finishes the lesson instead of moving to another
  /// exercise (including queued repeat exercises).
  bool get _isLastStep =>
      _currentIndex == _exercises.length - 1 &&
      (_isRepeatRun || _repeatQueue.isEmpty);

  Future<void> _handleCloseRequested() async {
    if (_closeDialogOpen) return;
    final canPopWithoutConfirm =
        _completed || (_currentIndex == 0 && !_answered);
    if (canPopWithoutConfirm) {
      widget.onBack();
      return;
    }

    _closeDialogOpen = true;
    try {
      final shouldLeave = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          shape: const RoundedRectangleBorder(
            borderRadius: ExpressiveMetrics.borderRadiusL,
          ),
          title: Text(dialogContext.l10n.t('Leave lesson?')),
          content: Text(
            dialogContext.l10n.t(
              'Your progress is saved. You can continue this lesson later.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(dialogContext.l10n.t('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(dialogContext.l10n.t('Leave')),
            ),
          ],
        ),
      );
      if (shouldLeave == true && mounted) {
        widget.onBack();
      }
    } finally {
      _closeDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = _completed
        ? KeyedSubtree(
            key: const ValueKey('lesson-complete'),
            child: _buildCompletionScreen(context),
          )
        : KeyedSubtree(
            key: const ValueKey('lesson-active'),
            child: _buildActiveLesson(context),
          );
    return PageMorph(
      direction: 1,
      enterFrom: const Offset(0.06, 0),
      scaleFrom: 0.98,
      fadeOutgoing: true,
      child: content,
    );
  }

  Widget _buildActiveLesson(BuildContext context) {
    if (_exercises.isEmpty) {
      return PracticeFrame(
        progress: 1,
        onClose: widget.onBack,
        title: _activeNode.title,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(ExpressiveMetrics.pageHorizontal),
            child: Text(
              context.l10n.t('No exercises available for this lesson.'),
              textAlign: TextAlign.center,
              style: ExpressiveMetrics.bodyMedium(context),
            ),
          ),
        ),
      );
    }

    final exercise = _currentExercise;
    if (exercise == null) {
      return const SizedBox.shrink();
    }

    final canPopWithoutConfirm =
        _completed || (_currentIndex == 0 && !_answered);

    final bar = _buildBottomBar(context, exercise);
    return PopScope(
      canPop: canPopWithoutConfirm,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_handleCloseRequested());
      },
      child: PracticeFrame(
        progress: _progress,
        onClose: () => unawaited(_handleCloseRequested()),
        title: _activeNode.title,
        stepKey: ValueKey('step_${_currentIndex}_${exercise.id}'),
        // Only Japanese and Korean have a second way of writing.
        showRomaji: _hasRomanization ? _showRomaji : null,
        onRomajiToggle: _hasRomanization ? _toggleRomaji : null,
        headerChips: [
          if (LearningLanguage.current.isJapanese)
            FilterChip(
              label: const Text('漢字'),
              selected: Furigana.enabled,
              showCheckmark: false,
              tooltip: context.l10n.t('Show kanji'),
              selectedColor: Theme.of(context).colorScheme.primary,
              labelStyle: TextStyle(
                color: Furigana.enabled
                    ? Theme.of(context).colorScheme.onPrimary
                    : Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w800,
              ),
              onSelected: (_) => _toggleKanji(),
            ),
        ],
        body: EdgeBleed(
          // The bar with the answer keeps its place above the edge.
          enabled: bar == null,
          builder: (context, bottom) => SingleChildScrollView(
            padding: const EdgeInsets.all(
              ExpressiveMetrics.pageHorizontal,
            ).copyWith(bottom: ExpressiveMetrics.pageHorizontal + bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildExerciseContent(context, exercise),
                // Quiet on purpose: for the bus, not an invitation to skip.
                if (!_answered &&
                    (exercise.kind == PathExerciseKind.listen ||
                        exercise.kind == PathExerciseKind.speak))
                  TextButton(
                    onPressed: () => _pause(exercise.kind),
                    style: TextButton.styleFrom(
                      foregroundColor: context.scheme.onSurfaceVariant,
                      minimumSize: const Size(
                        ExpressiveMetrics.minTouchTarget,
                        ExpressiveMetrics.minTouchTarget,
                      ),
                      textStyle: const TextStyle(fontSize: 13),
                    ),
                    child: Text(
                      context.l10n.t(
                        exercise.kind == PathExerciseKind.listen
                            ? 'Can’t listen now'
                            : 'Can’t speak now',
                      ),
                    ),
                  ),
                if (_isGenerated(exercise))
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      onPressed: _reportGenerated,
                      icon: const Icon(Icons.flag_outlined, size: 16),
                      label: Text(context.l10n.t('Report a mistake')),
                      style: TextButton.styleFrom(
                        foregroundColor: context.scheme.onSurfaceVariant,
                        minimumSize: const Size(
                          ExpressiveMetrics.minTouchTarget,
                          ExpressiveMetrics.minTouchTarget,
                        ),
                        textStyle: ExpressiveMetrics.subtitle(context),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        bottomBar: bar,
      ),
    );
  }

  Widget? _buildBottomBar(BuildContext context, PathExercise exercise) {
    final l10n = context.l10n;
    final buttonLabel = _isLastStep ? l10n.t('Finish') : l10n.t('Continue');

    // Speaking offers to go on after the first try; before that there is only
    // the quiet "not now".
    if (exercise is PathSpeakExercise && !_answered) return null;

    final ungraded =
        !exercise.graded ||
        exercise is PathWordCardsExercise ||
        exercise is PathDialogueExercise;
    if (ungraded) {
      return PracticeActionBar(
        label: buttonLabel,
        onPressed: _saving ? null : _onNext,
      );
    }

    if (!_answered) {
      if (exercise is! PathSentenceExercise) return null;
      return PracticeActionBar(
        label: l10n.t('Done'),
        onPressed: _selectedSentenceTiles.length == exercise.answer.length
            ? () => _checkSentence(exercise)
            : null,
      );
    }

    String? correctTitle;
    if (!_answeredCorrectly) {
      final answer = _correctAnswerText(exercise);
      if (answer != null) {
        correctTitle = l10n.t('Correct answer: {answer}', {'answer': answer});
      }
    }

    return FeedbackBar(
      isCorrect: _answeredCorrectly,
      correctAnswerTitle: correctTitle,
      buttonText: buttonLabel,
      onContinue: _onNext,
    );
  }

  String? _correctAnswerText(PathExercise exercise) {
    return switch (exercise) {
      PathChoiceExercise(:final options, :final answerIndex) =>
        options[answerIndex],
      PathListenExercise(:final word) => '${word.writing} (${word.meaning})',
      PathTypeExercise(:final word) =>
        word.reading.isEmpty || word.reading == word.writing
            ? '${word.writing} (${Romaji.toRomaji(word.writing)})'
            : '${word.writing} (${word.reading})',
      PathSentenceExercise(:final answer) => answer.join(' '),
      PathClozeExercise(:final options, :final answerIndex) =>
        options[answerIndex],
      _ => null,
    };
  }

  static bool get _hasRomanization =>
      LearningLanguage.current.isJapanese ||
      LearningLanguage.current == LearningLanguage.korean;

  String _romajiForWord(PathWord word) {
    final source = word.reading.isNotEmpty && word.reading != word.writing
        ? word.reading
        : word.writing;
    return Romaji.toRomaji(source);
  }

  String _romajiForReading(String text, String reading) {
    final source = reading.isNotEmpty && reading != text ? reading : text;
    return Romaji.toRomaji(source);
  }

  Widget _buildExerciseHeader(
    BuildContext context,
    String title, {
    String? text,
    String? detail,
    Widget? child,
  }) {
    // A card with nothing but its title shows it large instead of as a chip.
    final titleOnly = text == null && detail == null && child == null;
    return QuizPromptCard(
      label: titleOnly ? null : title.toUpperCase(),
      text: titleOnly ? title : text,
      detail: detail,
      child: child,
    );
  }

  Widget _buildOptionTile({
    required BuildContext context,
    required String text,
    required int index,
    required int answerIndex,
    required VoidCallback? onTap,
    String? overrideRomaji,
    bool romaji = true,
  }) {
    final helveticaReading = _showRomaji && romaji
        ? Romaji.toRomaji(text, overrideRomaji: overrideRomaji)
        : null;
    final reading =
        helveticaReading != null &&
            helveticaReading.isNotEmpty &&
            helveticaReading != text
        ? helveticaReading
        : null;

    return QuizOptionTile(
      index: index,
      text: text,
      reading: reading,
      status: !_answered
          ? QuizOptionStatus.idle
          : index == answerIndex
          ? QuizOptionStatus.correct
          : index == _selectedChoiceIndex
          ? QuizOptionStatus.wrong
          : QuizOptionStatus.dimmed,
      onTap: onTap,
    );
  }

  void _answerChoice(
    PathExercise exercise,
    int index,
    int answerIndex, {
    String? optionText,
  }) {
    if (_answered) return;
    // Only options in the learned language are read out.
    final inTarget = LearningLanguage.current.isJapanese
        ? JapaneseTts.containsJapanese(optionText ?? '')
        : exercise is! PathChoiceExercise || !exercise.japanesePrompt;
    if (optionText != null && inTarget) {
      unawaited(JapaneseTts.instance.speak(optionText));
    }
    final isCorrect = index == answerIndex;
    _recordAnswerResult(exercise, isCorrect);
    setState(() {
      _selectedChoiceIndex = index;
      _answered = true;
      _answeredCorrectly = isCorrect;
      if (!isCorrect) {
        _recordMistake();
      }
    });
  }

  /// An empty answer means "I don't know" and counts as a mistake.
  void _answerTyped(PathTypeExercise exercise, String input) {
    if (_answered) return;
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(JapaneseTts.instance.speak(exercise.word.writing));
    final isCorrect = exercise.accepts(input);
    _recordAnswerResult(exercise, isCorrect);
    setState(() {
      _answered = true;
      _answeredCorrectly = isCorrect;
      if (!isCorrect) _recordMistake();
    });
  }

  void _onSentenceTileSelected(PathExercise exercise, String tile) {
    if (_answered || exercise is! PathSentenceExercise) return;
    Haptics.tap();
    setState(() {
      _availableSentenceTiles.remove(tile);
      _selectedSentenceTiles.add(tile);
    });
  }

  /// Graded on "Done", so a mistap can still be fixed.
  void _checkSentence(PathSentenceExercise exercise) {
    if (_answered) return;
    final isCorrect =
        _selectedSentenceTiles.join(' ') == exercise.answer.join(' ');
    _recordAnswerResult(exercise, isCorrect);
    setState(() {
      _answered = true;
      _answeredCorrectly = isCorrect;
      if (!isCorrect) {
        _recordMistake();
      }
    });
  }

  void _moveSentenceTile(int from, int to) {
    Haptics.tap();
    setState(() {
      final tile = _selectedSentenceTiles.removeAt(from);
      _selectedSentenceTiles.insert(to, tile);
    });
  }

  void _onSentenceTileRemoved(String tile) {
    if (_answered) return;
    Haptics.tap();
    setState(() {
      _selectedSentenceTiles.remove(tile);
      _availableSentenceTiles.add(tile);
    });
  }

  void _onMatchLeftTap(PathMatchPair pair) {
    if (_answered) return;
    Haptics.tap();
    setState(() => _matchSelectedLeftWordId = pair.wordId);
  }

  void _onMatchRightTap(PathMatchExercise exercise, PathMatchPair pair) {
    final leftId = _matchSelectedLeftWordId;
    if (_answered || leftId == null) return;
    if (leftId == pair.wordId) {
      Haptics.tap();
      setState(() {
        _matchedPairWordIds.add(pair.wordId);
        // The meaning moves into the word's row, so the two can meet.
        final rows = List.of(_shuffledMatchPairs);
        final from = rows.indexWhere((other) => other.wordId == pair.wordId);
        final to = exercise.pairs.indexWhere(
          (other) => other.wordId == pair.wordId,
        );
        rows[from] = rows[to];
        rows[to] = pair;
        _shuffledMatchPairs = rows;
        unawaited(
          widget.store.recordPathWordResult(
            wordId: pair.wordId,
            correct: true,
            skill: PathSkill.recognition,
          ),
        );
        unawaited(_saveSession());
        _matchSelectedLeftWordId = null;
        if (_matchedPairWordIds.length == exercise.pairs.length) {
          _answered = true;
          _answeredCorrectly = true;
        }
      });
    } else {
      Haptics.warning();
      AnswerSound.play(false);
      unawaited(
        widget.store.recordPathWordResult(
          wordId: leftId,
          correct: false,
          skill: PathSkill.recognition,
        ),
      );
      _missedWordIds.add(leftId);
      unawaited(_saveSession());
      setState(() {
        _recordMistake();
        _matchSelectedLeftWordId = null;
      });
    }
  }

  Widget _buildSentenceTile(
    BuildContext context,
    String tile, {
    required bool selected,
    required VoidCallback? onTap,
  }) {
    final colors = quizTileColors(
      context,
      !selected
          ? QuizOptionStatus.idle
          : !_answered
          ? QuizOptionStatus.selected
          : _answeredCorrectly
          ? QuizOptionStatus.correct
          : QuizOptionStatus.wrong,
    );

    return ExpressiveTile(
      color: colors.background,
      radius: ExpressiveMetrics.borderRadiusM,
      padding: const EdgeInsets.symmetric(
        horizontal: ExpressiveMetrics.spacingM,
        vertical: ExpressiveMetrics.spacingS + 2,
      ),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 28, minWidth: 24),
        child: Text(
          _showRomaji && Romaji.toRomaji(tile) != tile
              ? '$tile\n${Romaji.toRomaji(tile)}'
              : tile,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: colors.text,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  /// A block in the answer: a tap takes it out, dragging it onto another one
  /// moves it there.
  Widget _buildPlacedTile(BuildContext context, int index, String tile) {
    final child = _buildSentenceTile(
      context,
      tile,
      selected: true,
      onTap: _answered ? null : () => _onSentenceTileRemoved(tile),
    );
    if (_answered) return child;
    return DragTarget<int>(
      onWillAcceptWithDetails: (drag) => drag.data != index,
      onAcceptWithDetails: (drag) => _moveSentenceTile(drag.data, index),
      builder: (context, hovering, _) => Draggable<int>(
        data: index,
        feedback: Material(type: MaterialType.transparency, child: child),
        childWhenDragging: Opacity(opacity: 0.3, child: child),
        child: AnimatedScale(
          scale: hovering.isEmpty ? 1 : 1.12,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutBack,
          child: child,
        ),
      ),
    );
  }

  /// Two columns of tiles. A found pair slides into one row and runs together
  /// into one shape, in the theme's accent.
  Widget _buildPairs(
    BuildContext context,
    PathMatchExercise exercise,
    List<PathMatchPair> pairs,
  ) {
    // Taller tiles for larger text.
    final row =
        96.0 *
        (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 2.0);
    const gap = ExpressiveMetrics.spacingM;
    const overlap = 28.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - gap) / 2;
        Widget place(PathMatchPair pair, int index, {required bool right}) {
          final done = _matchedPairWordIds.contains(pair.wordId);
          final inset = done ? (gap + overlap) / 2 : 0.0;
          return AnimatedPositioned(
            key: ValueKey('${right ? 'right' : 'left'}-${pair.wordId}'),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 550),
            curve: Curves.easeOutBack,
            left: right ? width + gap - inset : inset,
            top: index * row,
            width: width,
            height: row - ExpressiveMetrics.spacingS,
            child: _buildMatchTile(
              context,
              text: right ? pair.right : pair.left,
              reading: !right && _showRomaji
                  ? Romaji.toRomaji(pair.left)
                  : null,
              selected: !right && _matchSelectedLeftWordId == pair.wordId,
              matched: done,
              right: right,
              onTap: _answered || done
                  ? null
                  : right
                  ? () => _onMatchRightTap(exercise, pair)
                  : () => _onMatchLeftTap(pair),
            ),
          );
        }

        return SizedBox(
          height: pairs.length * row,
          child: Stack(
            children: [
              for (final (i, pair) in pairs.indexed)
                place(pair, i, right: false),
              for (final (i, pair) in _shuffledMatchPairs.indexed)
                place(pair, i, right: true),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMatchTile(
    BuildContext context, {
    required String text,
    String? reading,
    required bool selected,
    required bool matched,
    required bool right,
    required VoidCallback? onTap,
  }) {
    final scheme = context.scheme;
    final subtitle = reading != null && reading.isNotEmpty && reading != text
        ? reading
        : null;
    final colors = quizTileColors(
      context,
      selected ? QuizOptionStatus.selected : QuizOptionStatus.idle,
    );
    final accent = ExpressiveColors.of(context).accent;
    final background = !matched
        ? colors.background
        : right
        ? accent.withValues(alpha: 0.82)
        : scheme.primaryContainer;
    final fg = !matched
        ? colors.text
        : right
        ? (ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
              ? Colors.white
              : Colors.black87)
        : scheme.onPrimaryContainer;

    return ExpressiveTile(
      color: background,
      radius: matched
          ? ExpressiveMetrics.borderRadiusPill
          : ExpressiveMetrics.borderRadiusM,
      // Room for the text beside the overlap.
      padding: EdgeInsets.fromLTRB(
        matched && right ? 34 : ExpressiveMetrics.spacingS,
        ExpressiveMetrics.spacingXS,
        matched && !right ? 34 : ExpressiveMetrics.spacingS,
        ExpressiveMetrics.spacingXS,
      ),
      onTap: onTap,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                text,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 17,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: fg),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildExerciseContent(BuildContext context, PathExercise exercise) {
    final x = ExpressiveColors.of(context);
    final scheme = Theme.of(context).colorScheme;

    switch (exercise) {
      case PathWordCardsExercise(:final words):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildExerciseHeader(context, context.l10n.t('New Vocabulary')),
            const SizedBox(height: ExpressiveMetrics.spacingL),
            for (final (i, word) in words.indexed)
              StaggeredEntrance(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.only(
                    bottom: ExpressiveMetrics.spacingM,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: ExpressiveTile(
                      color: x.tile,
                      radius: ExpressiveMetrics.borderRadiusL,
                      padding: const EdgeInsets.symmetric(
                        horizontal: ExpressiveMetrics.spacingL,
                        vertical: ExpressiveMetrics.spacingL,
                      ),
                      onTap: () =>
                          unawaited(JapaneseTts.instance.speak(word.writing)),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                JapaneseText(
                                  word.writing,
                                  style: TextStyle(
                                    fontSize: 20,
                                    height: 1.25,
                                    fontWeight: FontWeight.w800,
                                    color: x.ink,
                                  ),
                                ),
                                if (_showRomaji) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    _romajiForWord(word),
                                    style: TextStyle(
                                      color: scheme.onSurfaceVariant,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                                // Under the word, so long ones keep the width.
                                const SizedBox(height: 4),
                                Text(
                                  word.meaning,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: x.ink,
                                    fontSize: 15,
                                    height: 1.3,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: ExpressiveMetrics.spacingS),
                          Icon(Icons.volume_up_rounded, color: scheme.primary),
                          const SizedBox(width: ExpressiveMetrics.spacingS),
                          SlowSpeakButton(word.writing, small: true),
                          SpeakBackButton(word.writing),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );

      case PathTypeExercise(:final word):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Beside a sideways keyboard only the word to type fits.
            if (TightSpace.of(context))
              Text(
                word.meaning,
                textAlign: TextAlign.center,
                style: ExpressiveMetrics.titleLarge(context),
              )
            else
              _buildExerciseHeader(
                context,
                context.l10n.t(
                  LearningLanguage.current.isJapanese
                      ? 'Type it in Japanese'
                      : 'Type it in the new language',
                ),
                text: word.meaning,
                detail: switch (LearningLanguage.current) {
                  LearningLanguage.japanese => context.l10n.t(
                    'Kana or romaji both work.',
                  ),
                  LearningLanguage.korean => context.l10n.t(
                    'Hangul or romanization both work.',
                  ),
                  _ => null,
                },
              ),
            SizedBox(
              height: TightSpace.of(context)
                  ? ExpressiveMetrics.spacingS
                  : ExpressiveMetrics.spacingXL,
            ),
            _TypedAnswer(
              key: ValueKey('typed_${_currentIndex}_${exercise.id}'),
              enabled: !_answered,
              onSubmit: (input) => _answerTyped(exercise, input),
            ),
          ],
        );

      case PathMatchExercise(:final pairs):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildExerciseHeader(
              context,
              context.l10n.t('Match the pairs'),
              detail: context.l10n.t('Tap a word, then its meaning.'),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingL),
            _buildPairs(context, exercise, pairs),
          ],
        );

      case PathChoiceExercise(
        :final prompt,
        :final promptReading,
        :final options,
        :final answerIndex,
      ):
        final romaji = _showRomaji
            ? Romaji.toRomaji(
                promptReading != null && promptReading.isNotEmpty
                    ? promptReading
                    : prompt,
              )
            : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildExerciseHeader(
              context,
              context.l10n.t('Select the correct meaning'),
              text: prompt,
              detail: romaji != null && romaji.isNotEmpty && romaji != prompt
                  ? romaji
                  : null,
            ),
            const SizedBox(height: ExpressiveMetrics.spacingL),
            QuizOptions(
              children: [
                for (var i = 0; i < options.length; i++)
                  _buildOptionTile(
                    context: context,
                    text: options[i],
                    index: i,
                    answerIndex: answerIndex,
                    onTap: _answered
                        ? null
                        : () => _answerChoice(
                            exercise,
                            i,
                            answerIndex,
                            optionText: options[i],
                          ),
                  ),
              ],
            ),
          ],
        );

      case PathListenExercise(:final word, :final options, :final answerIndex):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildExerciseHeader(
              context,
              context.l10n.t('Listen and choose'),
              detail: context.l10n.t('Tap to listen again'),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Keeps the big button in the middle.
                  const SizedBox(width: 68),
                  IconButton.filled(
                    onPressed: () =>
                        unawaited(JapaneseTts.instance.speak(word.writing)),
                    tooltip: context.l10n.t('Pronounce'),
                    icon: const Icon(Icons.volume_up_rounded, size: 44),
                    style: IconButton.styleFrom(
                      fixedSize: const Size(96, 96),
                      backgroundColor: scheme.onPrimary,
                      foregroundColor: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  SlowSpeakButton(word.writing),
                ],
              ),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingL),
            QuizOptions(
              children: [
                for (var i = 0; i < options.length; i++)
                  _buildOptionTile(
                    context: context,
                    text: options[i],
                    index: i,
                    answerIndex: answerIndex,
                    // Reading along would answer the listening question.
                    romaji: _answered,
                    onTap: _answered
                        ? null
                        : () => _answerChoice(
                            exercise,
                            i,
                            answerIndex,
                            optionText: options[i],
                          ),
                  ),
              ],
            ),
          ],
        );

      case PathSentenceExercise(:final sentence):
        // The whole sentence in romaji gives the order away; until the answer
        // each block carries its own.
        final romaji = _showRomaji && _answered
            ? _romajiForReading(sentence.ja, sentence.reading)
            : null;
        final displayRomaji =
            romaji != null && romaji.isNotEmpty && romaji != sentence.ja
            ? romaji
            : null;
        final borderColor = !_answered
            ? scheme.outlineVariant
            : _answeredCorrectly
            ? x.success.withValues(alpha: 0.6)
            : x.error.withValues(alpha: 0.6);
        final answerBackground = !_answered
            ? x.tile
            : _answeredCorrectly
            ? x.successContainer.withValues(alpha: 0.55)
            : x.errorContainer.withValues(alpha: 0.55);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildExerciseHeader(
              context,
              context.l10n.t('Build the sentence'),
              text: sentence.en,
              detail: displayRomaji,
            ),
            const SizedBox(height: ExpressiveMetrics.spacingXL),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
              constraints: const BoxConstraints(minHeight: 84),
              decoration: BoxDecoration(
                color: answerBackground,
                border: Border.all(color: borderColor),
                borderRadius: ExpressiveMetrics.borderRadiusL,
              ),
              child: _selectedSentenceTiles.isEmpty
                  ? Text(
                      context.l10n.t('Tap the words in order'),
                      style: ExpressiveMetrics.subtitle(context),
                    )
                  : Wrap(
                      spacing: ExpressiveMetrics.spacingS,
                      runSpacing: ExpressiveMetrics.spacingS,
                      children: [
                        for (final (i, tile) in _selectedSentenceTiles.indexed)
                          _buildPlacedTile(context, i, tile),
                      ],
                    ),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingL),
            Wrap(
              spacing: ExpressiveMetrics.spacingS,
              runSpacing: ExpressiveMetrics.spacingS,
              children: [
                for (final tile in _availableSentenceTiles)
                  _buildSentenceTile(
                    context,
                    tile,
                    selected: false,
                    onTap: _answered
                        ? null
                        : () => _onSentenceTileSelected(exercise, tile),
                  ),
              ],
            ),
          ],
        );

      case PathClozeExercise(
        :final display,
        :final options,
        :final answerIndex,
        :final sentence,
        :final blankedReading,
        :final grammar,
      ):
        final shownReading = !_answered
            ? blankedReading
            : grammar
            ? sentence.ja
            : sentence.reading;
        final romaji = _showRomaji && shownReading != null
            ? _romajiForReading(sentence.ja, shownReading)
            : null;
        final displayRomaji =
            romaji != null && romaji.isNotEmpty && romaji != sentence.ja
            ? romaji
            : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildExerciseHeader(
              context,
              context.l10n.t(grammar ? 'Grammar' : 'Fill in the blank'),
              // With no gap the learner picks the sentence for the meaning.
              text: display.isEmpty ? sentence.en : display,
              detail: [
                ?displayRomaji,
                if (display.isNotEmpty) sentence.en,
              ].join('\n'),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingL),
            QuizOptions(
              children: [
                for (var i = 0; i < options.length; i++)
                  _buildOptionTile(
                    context: context,
                    text: options[i],
                    index: i,
                    answerIndex: answerIndex,
                    onTap: _answered
                        ? null
                        : () => _answerChoice(
                            exercise,
                            i,
                            answerIndex,
                            optionText: options[i],
                          ),
                  ),
              ],
            ),
          ],
        );

      case PathSpeakExercise(:final text, :final reading, :final meaning):
        final romaji = _showRomaji && _hasRomanization
            ? _romajiForReading(text, reading)
            : '';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildExerciseHeader(
              context,
              context.l10n.t('Say it out loud'),
              text: meaning,
              detail: romaji.isEmpty || romaji == text ? null : romaji,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    onPressed: () =>
                        unawaited(JapaneseTts.instance.speak(text)),
                    tooltip: context.l10n.t('Pronounce'),
                    icon: const Icon(Icons.volume_up_rounded),
                    style: IconButton.styleFrom(
                      backgroundColor: context.scheme.onPrimary,
                      foregroundColor: context.scheme.primary,
                    ),
                  ),
                  SlowSpeakButton(text, small: true),
                ],
              ),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingL),
            SpeakBackPanel(
              text,
              LearningLanguage.current.speechTag,
              key: ValueKey(exercise.id),
              onTried: () {
                if (mounted && _currentExercise?.id == exercise.id) {
                  setState(() => _answered = true);
                }
              },
            ),
          ],
        );

      case PathDialogueExercise(:final lines):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildExerciseHeader(context, context.l10n.t('Dialogue Practice')),
            const SizedBox(height: ExpressiveMetrics.spacingL),
            for (final (i, line) in lines.indexed)
              StaggeredEntrance(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.only(
                    bottom: ExpressiveMetrics.spacingM,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: ExpressiveTile(
                      color: x.tile,
                      radius: ExpressiveMetrics.borderRadiusL,
                      padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
                      onTap: () =>
                          unawaited(JapaneseTts.instance.speak(line.ja)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: JapaneseText(
                                  '${line.speaker}: ${line.ja}',
                                  style: TextStyle(
                                    fontSize: 16,
                                    height: 1.3,
                                    fontWeight: FontWeight.w800,
                                    color: x.ink,
                                  ),
                                ),
                              ),
                              SlowSpeakButton(line.ja, small: true),
                              SpeakBackButton(line.ja),
                            ],
                          ),
                          if (_showRomaji) ...[
                            const SizedBox(height: 4),
                            Text(
                              _romajiForReading(line.ja, line.reading),
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 2),
                          Text(
                            line.en,
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 14,
                              height: 1.35,
                            ),
                          ),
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

  void _recordAnswerResult(PathExercise exercise, bool isCorrect) {
    final skill = exercise.skill ?? PathSkill.recognition;
    for (final wordId in exercise.wordIds) {
      unawaited(
        widget.store.recordPathWordResult(
          wordId: wordId,
          correct: isCorrect,
          skill: skill,
        ),
      );
    }
    if (!isCorrect) _missedWordIds.addAll(exercise.wordIds);
    unawaited(_saveSession());
  }

  void _recordMistake() {
    _totalMistakes++;
    final ex = _currentExercise;
    if (!_isRepeatRun && ex != null && ex.graded) {
      // Count each failed exercise once, even if a match round has several
      // mismatched taps, and queue it for one repetition at the end.
      if (!_repeatQueue.any((queued) => queued.id == ex.id)) {
        _firstAttemptMistakes++;
        _repeatQueue.add(ex);
      }
    }
  }

  void _onNext() {
    if (_saving) return;
    Haptics.tap();
    if (_currentIndex < _exercises.length - 1) {
      setState(() {
        _currentIndex++;
        _initExerciseState();
      });
      unawaited(_saveSession());
    } else if (!_isRepeatRun && _repeatQueue.isNotEmpty) {
      setState(() {
        _isRepeatRun = true;
        _repeatStart = _exercises.length;
        _exercises.addAll(_repeatQueue);
        _repeatQueue.clear();
        _currentIndex++;
        _initExerciseState();
      });
      unawaited(_saveSession());
    } else {
      unawaited(_completeLesson());
    }
  }

  Future<void> _completeLesson() async {
    if (_saving || _completed) return;
    _saving = true;
    final l10n = context.l10n;
    final flashcardTitle = l10n.t('Path: {title}', {
      // One deck for the whole unit, not one per short lesson.
      'title':
          widget.curriculum.unitById(_activeNode.unitId)?.title ??
          _activeNode.title,
    });
    _elapsedTime = DateTime.now().difference(_startTime);
    _stars = PathProgress.starsForMistakes(_firstAttemptMistakes);
    final gradedCount = _exercises.where((exercise) => exercise.graded).length;
    final accuracy = gradedCount == 0
        ? 1.0
        : (1 - _firstAttemptMistakes / gradedCount).clamp(0.0, 1.0).toDouble();
    final missedWords = <PathWord>[
      for (final id in _missedWordIds) ?widget.curriculum.wordById(id),
    ];
    final isAdaptiveReview = widget.curriculum.nodeById(_activeNode.id) == null;

    try {
      if (!isAdaptiveReview) {
        await widget.store.completePathLesson(
          lessonId: _activeNode.id,
          stars: _stars,
          accuracy: accuracy,
          mistakes: _firstAttemptMistakes,
          totalExercises: gradedCount,
          durationSeconds: _elapsedTime.inSeconds,
        );
      }
      await widget.store.clearPathSession(_activeNode.id);

      final words = widget.curriculum.wordsFor(_activeNode);
      if (words.isNotEmpty && !isAdaptiveReview) {
        await widget.store.savePathFlashcardSet(
          title: flashcardTitle,
          cards: [
            for (final word in words)
              {'front': word.writing, 'back': word.meaning, 'word_id': word.id},
          ],
        );
      }

      widget.onRecordActivity();
      if (!mounted) return;
      setState(() {
        _saving = false;
        _completed = true;
        _missedWords = missedWords;
      });
      unawaited(_loadCompletionNextUp());
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            l10n.t('Could not save your progress. Please try again.'),
          ),
        ),
      );
    }
  }

  Future<void> _loadCompletionNextUp() async {
    try {
      final lessons = await widget.store.getPathLessons();
      final kanaProgress = await widget.store.getKanaProgress();
      final stats = await widget.store.getPathWordStats();
      final attempts = await widget.store.getPathLessonAttempts();
      final sessions = await widget.store.getPathSessions();
      if (!mounted) return;
      final snapshot = PathProgress.build(
        curriculum: widget.curriculum,
        progress: lessons,
        kanaProgress: kanaProgress,
        wordStats: stats,
        attempts: attempts,
        sessions: sessions,
      );
      setState(() {
        _completionSnapshot = snapshot;
        _activeWordStats = stats;
      });
    } catch (_) {
      // The result screen still works without the next-up card.
    }
  }

  void _restartLesson() {
    Haptics.tap();
    final nextAttempt = _attemptCount + 1;
    setState(() {
      _attemptCount = nextAttempt;
      _currentIndex = 0;
      _firstAttemptMistakes = 0;
      _totalMistakes = 0;
      _stars = 3;
      _completed = false;
      _saving = false;
      _isRepeatRun = false;
      _repeatStart = null;
      _repeatQueue.clear();
      _missedWordIds.clear();
      _missedWords = const [];
      _completionSnapshot = null;
      _exercises = _buildExercises();
      _startTime = DateTime.now();
      _elapsedTime = Duration.zero;
      _initExerciseState();
    });
    unawaited(widget.store.clearPathSession(_activeNode.id));
  }

  void _practiceWords(List<PathWord> words, {String? title}) {
    if (words.isEmpty) return;
    Haptics.tap();
    final node = buildAdaptiveReviewNode(
      curriculum: widget.curriculum,
      words: words,
      title: title ?? context.l10n.t('Review'),
    );
    setState(() {
      _activeNode = node;
      _activeWordStats = _completionSnapshot?.wordStats ?? _activeWordStats;
      _attemptCount = 0;
      _exercises = _buildExercises();
      _currentIndex = 0;
      _firstAttemptMistakes = 0;
      _totalMistakes = 0;
      _stars = 3;
      _completed = false;
      _saving = false;
      _isRepeatRun = false;
      _repeatStart = null;
      _repeatQueue.clear();
      _missedWordIds.clear();
      _missedWords = const [];
      _completionSnapshot = null;
      _startTime = DateTime.now();
      _elapsedTime = Duration.zero;
      _initExerciseState();
    });
    unawaited(widget.store.clearPathSession(node.id));
  }

  Widget _buildCompletionScreen(BuildContext context) {
    final wordsCount = widget.curriculum.wordsFor(_activeNode).length;
    final minutes = _elapsedTime.inMinutes;
    final seconds = _elapsedTime.inSeconds % 60;
    final timeFormatted =
        '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        child: ResultView(
          title: context.l10n.t('Lesson Complete'),
          subtitle: _activeNode.title,
          stars: _stars,
          highlight: XpEarnedCard(
            store: widget.store,
            earned: Xp.lesson,
            aiExercises: _exercises.where(_isGenerated).length,
          ),
          metrics: [
            ResultMetric(
              icon: Icons.timer_outlined,
              value: timeFormatted,
              label: context.l10n.t('Time'),
            ),
            ResultMetric(
              icon: Icons.close_rounded,
              value: '$_totalMistakes',
              label: context.l10n.t('Wrong'),
            ),
            if (wordsCount > 0)
              ResultMetric(
                icon: Icons.menu_book_rounded,
                value: '$wordsCount',
                label: context.l10n.t('Words'),
              ),
          ],
          extra: _buildCompletionExtra(context),
          primaryActionLabel: context.l10n.t('Back to Path'),
          onPrimaryAction: widget.onBack,
          secondaryActionLabel: context.l10n.t('Repeat Lesson'),
          onSecondaryAction: _restartLesson,
        ),
      ),
    );
  }

  Widget _buildCompletionExtra(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final x = ExpressiveColors.of(context);
    final cards = <Widget>[];

    if (_missedWords.isNotEmpty) {
      cards.add(
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
          decoration: BoxDecoration(
            color: x.tile,
            borderRadius: ExpressiveMetrics.borderRadiusL,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.t('Words to review'),
                style: TextStyle(
                  color: x.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: ExpressiveMetrics.spacingS),
              for (final word in _missedWords)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          word.writing,
                          style: TextStyle(
                            color: x.ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: ExpressiveMetrics.spacingS),
                      Flexible(
                        child: Text(
                          word.meaning,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: ExpressiveMetrics.spacingS),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonal(
                  onPressed: () => _practiceWords(_missedWords),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(
                      ExpressiveMetrics.minTouchTarget,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(l10n.t('Practice these words')),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final snapshot = _completionSnapshot;
    if (snapshot != null) {
      final weakWords = snapshot.weakWords;
      final dueCount = snapshot.dueWordCount;
      final weakCount = snapshot.weakWordCount;
      final nextNode = snapshot.current;
      if (weakWords.isNotEmpty || dueCount > 0 || nextNode != null) {
        cards.add(
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
            decoration: BoxDecoration(
              color: x.tileAlt,
              borderRadius: ExpressiveMetrics.borderRadiusL,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.t('Next up'),
                  style: TextStyle(
                    color: x.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (nextNode != null) ...[
                  const SizedBox(height: ExpressiveMetrics.spacingXS),
                  Text(
                    nextNode.node.title,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                if (weakWords.isNotEmpty || dueCount > 0) ...[
                  const SizedBox(height: ExpressiveMetrics.spacingXS),
                  Text(
                    l10n.t('{due} due · {weak} weak', {
                      'due': dueCount,
                      'weak': weakCount,
                    }),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (weakWords.isNotEmpty) ...[
                  const SizedBox(height: ExpressiveMetrics.spacingS),
                  for (final word in weakWords.take(4))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              word.writing,
                              style: TextStyle(
                                color: x.ink,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: ExpressiveMetrics.spacingS),
                          Flexible(
                            child: Text(
                              word.meaning,
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                if (snapshot.reviewWords.isNotEmpty) ...[
                  const SizedBox(height: ExpressiveMetrics.spacingS),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => _practiceWords(
                        snapshot.reviewWords,
                        title: l10n.t('Review due'),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.primary,
                        foregroundColor: scheme.onPrimary,
                        minimumSize: const Size.fromHeight(
                          ExpressiveMetrics.minTouchTarget,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        l10n.t('Review due ({count})', {
                          'count': snapshot.reviewCount,
                        }),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      }
    }

    if (cards.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < cards.length; index++) ...[
          if (index > 0) const SizedBox(height: ExpressiveMetrics.spacingM),
          cards[index],
        ],
      ],
    );
  }
}

class _TypedAnswer extends StatefulWidget {
  const _TypedAnswer({
    required this.enabled,
    required this.onSubmit,
    super.key,
  });

  final bool enabled;
  final ValueChanged<String> onSubmit;

  @override
  State<_TypedAnswer> createState() => _TypedAnswerState();
}

class _TypedAnswerState extends State<_TypedAnswer> {
  final TextEditingController _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _submit() {
    if (_input.text.trim().isNotEmpty) widget.onSubmit(_input.text);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _input,
        enabled: widget.enabled,
        autocorrect: false,
        enableSuggestions: false,
        textAlign: TextAlign.center,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        decoration: InputDecoration(
          border: const OutlineInputBorder(
            borderRadius: ExpressiveMetrics.borderRadiusL,
          ),
          suffixIcon: widget.enabled && TightSpace.of(context)
              ? IconButton(
                  tooltip: context.l10n.t('Check'),
                  onPressed: _submit,
                  icon: const Icon(Icons.check_rounded),
                )
              : null,
        ),
      ),
      if (widget.enabled && !TightSpace.of(context)) ...[
        const SizedBox(height: ExpressiveMetrics.spacingM),
        FilledButton(onPressed: _submit, child: Text(context.l10n.t('Check'))),
        TextButton(
          onPressed: () => widget.onSubmit(''),
          child: Text(context.l10n.t('I don’t know')),
        ),
      ],
    ],
  );
}
