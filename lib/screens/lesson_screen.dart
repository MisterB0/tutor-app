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
import '../path/path_progress.dart';
import '../path/path_settings.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/haptics.dart';
import '../util/japanese_tts.dart';
import '../widgets/expressive_components.dart';
import '../widgets/feedback_bar.dart';
import '../widgets/page_morph.dart';
import '../widgets/practice_frame.dart';
import '../widgets/result_view.dart';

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

  int? _selectedChoiceIndex;
  bool _answered = false;
  bool _answeredCorrectly = false;
  bool _isRepeatRun = false;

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
      knownWords: widget.curriculum.knownWordsBefore(_activeNode),
      listeningAvailable: true,
      attemptCount: _attemptCount,
      wordStats: _activeWordStats,
    );
  }

  /// Whether [exercise] shows text the model wrote, which can be reported.
  bool _isGenerated(PathExercise exercise) => switch (exercise) {
    PathSentenceExercise(:final sentence) ||
    PathClozeExercise(:final sentence) => !widget.curriculum
        .sentencesFor(_activeNode)
        .any((fixed) => fixed.ja == sentence.ja),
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
      final saved = await widget.store.getPathSession(_activeNode.id);
      if (!mounted || saved == null || _completed || _answered) return;
      final savedAttempt = (saved['attemptCount'] as num?)?.toInt();
      if (savedAttempt != null && savedAttempt != _attemptCount) {
        _attemptCount = savedAttempt;
        _exercises = _buildExercises();
      }
      var index = (saved['currentIndex'] as num?)?.toInt() ?? 0;
      final savedExerciseId = saved['exerciseId'] as String?;
      if (savedExerciseId != null) {
        final match = _exercises.indexWhere(
          (exercise) => exercise.id == savedExerciseId,
        );
        if (match >= 0) index = match;
      }
      if (index <= 0 || index >= _exercises.length) return;
      setState(() {
        _currentIndex = index;
        _initExerciseState();
      });
    } catch (_) {
      // A missing or corrupt session simply starts the lesson from the top.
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
      });
    } catch (_) {
      // Session persistence is best-effort.
    }
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await widget.store.loadPathPreferences();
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
    }
  }

  PathExercise? get _currentExercise {
    if (_exercises.isEmpty) return null;
    if (_currentIndex < _exercises.length) {
      return _exercises[_currentIndex];
    }
    return null;
  }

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
        showRomaji: _showRomaji,
        onRomajiToggle: _toggleRomaji,
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(ExpressiveMetrics.pageHorizontal),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildExerciseContent(context, exercise),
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
        bottomBar: _buildBottomBar(context, exercise),
      ),
    );
  }

  Widget? _buildBottomBar(BuildContext context, PathExercise exercise) {
    final l10n = context.l10n;
    final buttonLabel = _isLastStep
        ? l10n.t('Finish')
        : l10n.t('Continue');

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

    if (!_answered) return null;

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
    String? subtitle,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: ExpressiveMetrics.titleMedium(context)),
        if (subtitle != null) ...[
          const SizedBox(height: ExpressiveMetrics.spacingS),
          Text(
            subtitle,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 15,
              height: 1.35,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildOptionTile({
    required BuildContext context,
    required String text,
    required int index,
    required int answerIndex,
    required VoidCallback? onTap,
    String? overrideRomaji,
  }) {
    final x = ExpressiveColors.of(context);
    final helveticaReading = _showRomaji
        ? Romaji.toRomaji(text, overrideRomaji: overrideRomaji)
        : null;
    final reading = helveticaReading != null &&
            helveticaReading.isNotEmpty &&
            helveticaReading != text
        ? helveticaReading
        : null;
    final isSelected = _selectedChoiceIndex == index;
    final isCorrect = index == answerIndex;

    Color bgColor = x.tile;
    Color fgColor = x.ink;
    Widget? icon;

    if (_answered) {
      if (isSelected) {
        if (isCorrect) {
          bgColor = x.successContainer;
          fgColor = x.success;
          icon = Icon(Icons.check_circle_rounded, color: x.success, size: 24);
        } else {
          bgColor = x.errorContainer;
          fgColor = x.error;
          icon = Icon(Icons.cancel_rounded, color: x.error, size: 24);
        }
      } else if (isCorrect) {
        bgColor = x.successContainer.withValues(alpha: 0.5);
        fgColor = x.success;
        icon = Icon(
          Icons.check_circle_outline_rounded,
          color: x.success,
          size: 24,
        );
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingM),
      child: SizedBox(
        width: double.infinity,
        child: ExpressiveTile(
          color: bgColor,
          radius: ExpressiveMetrics.borderRadiusL,
          padding: const EdgeInsets.symmetric(
            horizontal: ExpressiveMetrics.spacingL + 4,
            vertical: ExpressiveMetrics.spacingL,
          ),
          onTap: onTap,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      text,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        height: 1.25,
                        fontWeight: FontWeight.w800,
                        color: fgColor,
                      ),
                    ),
                    if (reading != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        reading,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: fgColor.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (icon != null) ...[
                const SizedBox(width: ExpressiveMetrics.spacingS),
                icon,
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _answerChoice(
    PathExercise exercise,
    int index,
    int answerIndex, {
    String? optionText,
  }) {
    if (_answered) return;
    if (optionText != null && JapaneseTts.containsJapanese(optionText)) {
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
      if (_selectedSentenceTiles.length == exercise.answer.length) {
        final isCorrect =
            _selectedSentenceTiles.join(' ') == exercise.answer.join(' ');
        _recordAnswerResult(exercise, isCorrect);
        _answered = true;
        _answeredCorrectly = isCorrect;
        if (!isCorrect) {
          _recordMistake();
        }
      }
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
    final scheme = Theme.of(context).colorScheme;
    final x = ExpressiveColors.of(context);

    Color background;
    Color foreground;
    if (selected && _answered) {
      background = _answeredCorrectly ? x.successContainer : x.errorContainer;
      foreground = _answeredCorrectly ? x.success : x.error;
    } else if (selected) {
      background = scheme.primaryContainer;
      foreground = scheme.onPrimaryContainer;
    } else {
      background = x.tile;
      foreground = x.ink;
    }

    return ExpressiveTile(
      color: background,
      radius: ExpressiveMetrics.borderRadiusM,
      padding: const EdgeInsets.symmetric(
        horizontal: ExpressiveMetrics.spacingM,
        vertical: ExpressiveMetrics.spacingS + 2,
      ),
      onTap: onTap,
      child: Text(
        tile,
        style: TextStyle(
          color: foreground,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildMatchTile(
    BuildContext context, {
    required String text,
    String? reading,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final x = ExpressiveColors.of(context);
    final subtitle = reading != null && reading.isNotEmpty && reading != text
        ? reading
        : null;
    final fg = selected ? scheme.onPrimaryContainer : x.ink;

    return Padding(
      padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingS),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72),
        child: ExpressiveTile(
          color: selected ? scheme.primaryContainer : x.tile,
          radius: ExpressiveMetrics.borderRadiusM,
          padding: const EdgeInsets.symmetric(
            horizontal: ExpressiveMetrics.spacingM,
            vertical: ExpressiveMetrics.spacingM,
          ),
          onTap: onTap,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  text,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: selected
                          ? scheme.onPrimaryContainer.withValues(alpha: 0.8)
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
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
            for (final word in words)
              Padding(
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
                              Text(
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
                            ],
                          ),
                        ),
                        const SizedBox(width: ExpressiveMetrics.spacingM),
                        Expanded(
                          child: Text(
                            word.meaning,
                            textAlign: TextAlign.right,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: x.ink,
                              fontSize: 15,
                              height: 1.3,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: ExpressiveMetrics.spacingS),
                        Icon(Icons.volume_up_rounded, color: scheme.primary),
                      ],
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
            _buildExerciseHeader(
              context,
              context.l10n.t('Type it in Japanese'),
              subtitle: context.l10n.t('Kana or romaji both work.'),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingXL),
            Text(
              word.meaning,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 28,
                height: 1.25,
                fontWeight: FontWeight.w800,
                color: x.ink,
              ),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingXL),
            _TypedAnswer(
              key: ValueKey('typed_${_currentIndex}_${exercise.id}'),
              enabled: !_answered,
              onSubmit: (input) => _answerTyped(exercise, input),
            ),
          ],
        );

      case PathMatchExercise(:final pairs):
        final unmatchedLeft = pairs
            .where((pair) => !_matchedPairWordIds.contains(pair.wordId))
            .toList(growable: false);
        final unmatchedRight = _shuffledMatchPairs
            .where((pair) => !_matchedPairWordIds.contains(pair.wordId))
            .toList(growable: false);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildExerciseHeader(
              context,
              context.l10n.t('Match the pairs'),
              subtitle: context.l10n.t('Tap a word, then its meaning.'),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingL),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final pair in unmatchedLeft)
                        _buildMatchTile(
                          context,
                          text: pair.left,
                          reading: _showRomaji
                              ? Romaji.toRomaji(pair.left)
                              : null,
                          selected: _matchSelectedLeftWordId == pair.wordId,
                          onTap: _answered
                              ? null
                              : () => _onMatchLeftTap(pair),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: ExpressiveMetrics.spacingM),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final pair in unmatchedRight)
                        _buildMatchTile(
                          context,
                          text: pair.right,
                          selected: false,
                          onTap: _answered
                              ? null
                              : () => _onMatchRightTap(exercise, pair),
                        ),
                    ],
                  ),
                ),
              ],
            ),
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
            ),
            const SizedBox(height: ExpressiveMetrics.spacingXL),
            SizedBox(
              width: double.infinity,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    prompt,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 32,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: x.ink,
                    ),
                  ),
                  if (romaji != null &&
                      romaji.isNotEmpty &&
                      romaji != prompt) ...[
                    const SizedBox(height: ExpressiveMetrics.spacingXS + 2),
                    Text(
                      romaji,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingXL),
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
        );

      case PathListenExercise(:final word, :final options, :final answerIndex):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildExerciseHeader(
              context,
              context.l10n.t('Listen and choose'),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingXL),
            Center(
              child: IconButton.filled(
                onPressed: () =>
                    unawaited(JapaneseTts.instance.speak(word.writing)),
                tooltip: context.l10n.t('Pronounce in Japanese'),
                icon: const Icon(Icons.volume_up_rounded, size: 44),
                style: IconButton.styleFrom(
                  fixedSize: const Size(96, 96),
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                ),
              ),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingS),
            SizedBox(
              width: double.infinity,
              child: Text(
                context.l10n.t('Tap to listen again'),
                textAlign: TextAlign.center,
                style: ExpressiveMetrics.subtitle(context),
              ),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingXL),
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
        );

      case PathSentenceExercise(:final sentence):
        final romaji = _showRomaji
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
              subtitle: sentence.en,
            ),
            if (displayRomaji != null) ...[
              const SizedBox(height: ExpressiveMetrics.spacingXS + 2),
              Text(
                displayRomaji,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: x.ink,
                ),
              ),
            ],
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
                        for (final tile in _selectedSentenceTiles)
                          _buildSentenceTile(
                            context,
                            tile,
                            selected: true,
                            onTap: _answered
                                ? null
                                : () => _onSentenceTileRemoved(tile),
                          ),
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
      ):
        final romaji = _showRomaji
            ? _romajiForReading(sentence.ja, sentence.reading)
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
              context.l10n.t('Fill in the blank'),
              subtitle: sentence.en,
            ),
            const SizedBox(height: ExpressiveMetrics.spacingXL),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
              decoration: BoxDecoration(
                color: x.tile,
                borderRadius: ExpressiveMetrics.borderRadiusXL,
              ),
              child: Column(
                children: [
                  Text(
                    display,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 26,
                      height: 1.35,
                      fontWeight: FontWeight.w800,
                      color: x.ink,
                    ),
                  ),
                  if (displayRomaji != null) ...[
                    const SizedBox(height: ExpressiveMetrics.spacingXS + 2),
                    Text(
                      displayRomaji,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingXL),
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
        );

      case PathDialogueExercise(:final lines):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildExerciseHeader(
              context,
              context.l10n.t('Dialogue Practice'),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingL),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(
                  bottom: ExpressiveMetrics.spacingM,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: ExpressiveTile(
                    color: x.tile,
                    radius: ExpressiveMetrics.borderRadiusL,
                    padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
                    onTap: () => unawaited(JapaneseTts.instance.speak(line.ja)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${line.speaker}: ${line.ja}',
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.3,
                            fontWeight: FontWeight.w800,
                            color: x.ink,
                          ),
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
      'title': _activeNode.title,
    });
    _elapsedTime = DateTime.now().difference(_startTime);
    _stars = PathProgress.starsForMistakes(_firstAttemptMistakes);
    final gradedCount = _exercises
        .where((exercise) => exercise.graded)
        .length;
    final accuracy = gradedCount == 0
        ? 1.0
        : (1 - _firstAttemptMistakes / gradedCount)
              .clamp(0.0, 1.0)
              .toDouble();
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
              {
                'front': word.writing,
                'back': word.meaning,
              },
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
  const _TypedAnswer({required this.enabled, required this.onSubmit, super.key});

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
        decoration: const InputDecoration(
          border: OutlineInputBorder(
            borderRadius: ExpressiveMetrics.borderRadiusL,
          ),
        ),
      ),
      if (widget.enabled) ...[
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
