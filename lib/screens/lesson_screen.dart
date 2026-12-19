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
import '../path/path_models.dart';
import '../path/path_progress.dart';
import '../path/path_settings.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/haptics.dart';
import '../util/japanese_tts.dart';
import '../widgets/expressive_components.dart';
import '../widgets/feedback_bar.dart';
import '../widgets/practice_frame.dart';
import '../widgets/result_view.dart';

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
  late List<PathExercise> _exercises = LessonBuilder.build(
    node: widget.node,
    words: widget.curriculum.wordsFor(widget.node),
    sentences: widget.curriculum.sentencesFor(widget.node),
    dialogue: widget.curriculum.dialogueFor(widget.node),
    knownWords: widget.curriculum.knownWordsBefore(widget.node),
    listeningAvailable: true,
  );

  final List<PathExercise> _repeatQueue = [];
  late final DateTime _startTime = DateTime.now();
  Duration _elapsedTime = Duration.zero;

  int _currentIndex = 0;
  int _firstAttemptMistakes = 0;
  int _totalMistakes = 0;
  bool _completed = false;
  int _stars = 3;
  bool _showRomaji = true;

  int? _selectedChoiceIndex;
  bool _answered = false;
  bool _answeredCorrectly = false;
  bool _isRepeatRun = false;

  final List<String> _selectedSentenceTiles = [];
  late List<String> _availableSentenceTiles = [];

  // Match exercise state
  String? _matchSelectedLeftWordId;
  final Set<String> _matchedPairWordIds = {};

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _initExerciseState();
  }

  Future<void> _loadPreferences() async {
    final prefs = await widget.store.loadPathPreferences();
    if (mounted) {
      setState(() => _showRomaji = prefs.showRomaji);
    }
  }

  Future<void> _toggleRomaji() async {
    Haptics.tap();
    final newSetting = !_showRomaji;
    setState(() => _showRomaji = newSetting);
    final prefs = await widget.store.loadPathPreferences();
    await widget.store.savePathPreferences(prefs.copyWith(showRomaji: newSetting));
  }

  void _initExerciseState() {
    _selectedChoiceIndex = null;
    _answered = false;
    _answeredCorrectly = false;
    _selectedSentenceTiles.clear();
    _matchSelectedLeftWordId = null;
    _matchedPairWordIds.clear();

    final ex = _currentExercise;
    if (ex != null && ex is PathSentenceExercise) {
      _availableSentenceTiles = List.of(ex.tiles);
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
    if (_exercises.isEmpty) return 1.0;
    final total = _exercises.length;
    return (_currentIndex / total).clamp(0.0, 1.0);
  }

  Future<void> _handleCloseRequested() async {
    final canPopWithoutConfirm = _completed || (_currentIndex == 0 && !_answered);
    if (canPopWithoutConfirm) {
      widget.onBack();
      return;
    }

    final shouldLeave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: ExpressiveMetrics.borderRadiusL),
        title: Text(context.l10n.t('Leave lesson?')),
        content: Text(context.l10n.t('Your progress in this lesson will be lost.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.l10n.t('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.l10n.t('Leave')),
          ),
        ],
      ),
    );

    if (shouldLeave == true && mounted) {
      widget.onBack();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_completed) {
      return _buildCompletionScreen(context);
    }

    if (_exercises.isEmpty) {
      return Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        appBar: AppBar(title: Text(widget.node.title)),
        body: Center(
          child: Text(context.l10n.t('No exercises available for this lesson.')),
        ),
      );
    }

    final exercise = _currentExercise;
    if (exercise == null) {
      return const SizedBox.shrink();
    }

    final canPopWithoutConfirm = _completed || (_currentIndex == 0 && !_answered);

    return PopScope(
      canPop: canPopWithoutConfirm,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_handleCloseRequested());
      },
      child: PracticeFrame(
        progress: _progress,
        onClose: () => unawaited(_handleCloseRequested()),
        title: widget.node.title,
        stepKey: ValueKey('step_$_currentIndex'),
      headerChips: [
        InkWell(
          onTap: _toggleRomaji,
          borderRadius: ExpressiveMetrics.borderRadiusS,
          child: Container(
            constraints: const BoxConstraints(
              minWidth: ExpressiveMetrics.minTouchTarget,
              minHeight: ExpressiveMetrics.minTouchTarget,
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _showRomaji ? Icons.translate_rounded : Icons.g_translate_outlined,
                  size: 18,
                  color: _showRomaji
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Text(
                  'Romaji',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _showRomaji
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
        child: _buildExerciseContent(context, exercise),
      ),
      bottomBar: _buildBottomBar(context, exercise),
    ),
  );
}

  Widget? _buildBottomBar(BuildContext context, PathExercise exercise) {
    if (!exercise.graded || exercise is PathWordCardsExercise || exercise is PathDialogueExercise) {
      return Container(
        padding: EdgeInsets.only(
          left: ExpressiveMetrics.spacingL,
          right: ExpressiveMetrics.spacingL,
          top: ExpressiveMetrics.spacingM,
          bottom: MediaQuery.of(context).padding.bottom + ExpressiveMetrics.spacingM,
        ),
        child: SizedBox(
          height: ExpressiveMetrics.minTouchTarget,
          child: FilledButton(
            onPressed: () => _onNext(),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              shape: const RoundedRectangleBorder(
                borderRadius: ExpressiveMetrics.borderRadiusM,
              ),
            ),
            child: Text(
              _currentIndex == _exercises.length - 1
                  ? context.l10n.t('Finish')
                  : context.l10n.t('Continue'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      );
    }

    if (!_answered) {
      return null;
    }

    String? correctTitle;
    String? correctSubtitle;

    if (!_answeredCorrectly) {
      if (exercise is PathChoiceExercise) {
        correctTitle = 'Richtige Antwort: ${exercise.options[exercise.answerIndex]}';
      } else if (exercise is PathListenExercise) {
        correctTitle = 'Richtige Antwort: ${exercise.word.writing} (${exercise.word.meaning})';
      } else if (exercise is PathSentenceExercise) {
        correctTitle = 'Richtige Antwort: ${exercise.answer.join(" ")}';
      } else if (exercise is PathClozeExercise) {
        correctTitle = 'Richtige Antwort: ${exercise.options[exercise.answerIndex]}';
      }
    }

    return FeedbackBar(
      isCorrect: _answeredCorrectly,
      correctAnswerTitle: correctTitle,
      correctAnswerSubtitle: correctSubtitle,
      buttonText: _currentIndex == _exercises.length - 1
          ? context.l10n.t('Finish')
          : context.l10n.t('Continue'),
      onContinue: _onNext,
    );
  }

  Widget _buildOptionTile({
    required BuildContext context,
    required String text,
    required int index,
    required int answerIndex,
    required VoidCallback onTap,
    String? overrideRomaji,
  }) {
    final x = ExpressiveColors.of(context);
    final reading = _showRomaji ? Romaji.toRomaji(text, overrideRomaji: overrideRomaji) : null;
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
        icon = Icon(Icons.check_circle_outline_rounded, color: x.success, size: 24);
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingM),
      child: SizedBox(
        width: double.infinity,
        child: ExpressiveTile(
          color: bgColor,
          radius: ExpressiveMetrics.borderRadiusM,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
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
                        fontWeight: FontWeight.w800,
                        color: fgColor,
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

  Widget _buildExerciseContent(BuildContext context, PathExercise exercise) {
    final x = ExpressiveColors.of(context);
    final scheme = Theme.of(context).colorScheme;

    switch (exercise) {
      case PathWordCardsExercise(:final words):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.t('New Vocabulary'),
              style: ExpressiveMetrics.titleLarge(context),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingL),
            for (final word in words)
              Padding(
                padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingM),
                child: SizedBox(
                  width: double.infinity,
                  child: ExpressiveTile(
                    color: x.tile,
                    radius: ExpressiveMetrics.borderRadiusM,
                    onTap: () => unawaited(JapaneseTts.instance.speak(word.writing)),
                    child: Padding(
                      padding: const EdgeInsets.all(ExpressiveMetrics.spacingM),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  word.writing,
                                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                                ),
                                if (_showRomaji)
                                  Text(
                                    Romaji.toRomaji(word.writing, overrideRomaji: word.reading),
                                    style: TextStyle(
                                      color: scheme.onSurfaceVariant,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            word.meaning,
                            style: TextStyle(
                              color: x.ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: ExpressiveMetrics.spacingS),
                          Icon(Icons.volume_up_rounded, color: scheme.primary),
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
        if (isFinished && !_answered) {
          _answered = true;
          _answeredCorrectly = true;
        }
        final shuffledRight = List.of(pairs)..shuffle(math.Random(_currentIndex));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.t('Match the pairs'),
              style: ExpressiveMetrics.titleMedium(context),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingL),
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
                            padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingS),
                            child: SizedBox(
                              height: 76,
                              width: double.infinity,
                              child: ExpressiveTile(
                                color: _matchSelectedLeftWordId == pair.wordId
                                    ? scheme.primaryContainer
                                    : x.tile,
                                radius: ExpressiveMetrics.borderRadiusM,
                                onTap: () {
                                  Haptics.tap();
                                  setState(() => _matchSelectedLeftWordId = pair.wordId);
                                },
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        pair.left,
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          color: _matchSelectedLeftWordId == pair.wordId
                                              ? scheme.onPrimaryContainer
                                              : x.ink,
                                        ),
                                      ),
                                      if (_showRomaji)
                                        Text(
                                          Romaji.toRomaji(pair.left),
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
                const SizedBox(width: ExpressiveMetrics.spacingM),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final pair in shuffledRight)
                        if (!_matchedPairWordIds.contains(pair.wordId))
                          Padding(
                            padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingS),
                            child: SizedBox(
                              height: 76,
                              width: double.infinity,
                              child: ExpressiveTile(
                                color: x.tile,
                                radius: ExpressiveMetrics.borderRadiusM,
                                onTap: () {
                                  if (_matchSelectedLeftWordId == null) return;
                                  Haptics.tap();
                                  setState(() {
                                    if (_matchSelectedLeftWordId == pair.wordId) {
                                      _matchedPairWordIds.add(pair.wordId);
                                      unawaited(widget.store.recordPathWordResult(wordId: pair.wordId, correct: true));
                                      _matchSelectedLeftWordId = null;
                                      if (_matchedPairWordIds.length == pairs.length) {
                                        _answered = true;
                                        _answeredCorrectly = true;
                                      }
                                    } else {
                                      Haptics.warning();
                                      if (_matchSelectedLeftWordId != null) {
                                        unawaited(widget.store.recordPathWordResult(wordId: _matchSelectedLeftWordId!, correct: false));
                                      }
                                      _recordMistake();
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
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: x.ink,
                                      ),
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
            Text(
              context.l10n.t('Select the correct meaning'),
              style: ExpressiveMetrics.titleMedium(context),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingXL),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    prompt,
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: x.ink,
                    ),
                  ),
                  if (_showRomaji) ...[
                    const SizedBox(height: 6),
                    Text(
                      Romaji.toRomaji(prompt),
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
            const SizedBox(height: ExpressiveMetrics.spacingXXL),
            for (var i = 0; i < options.length; i++)
              _buildOptionTile(
                context: context,
                text: options[i],
                index: i,
                answerIndex: answerIndex,
                onTap: _answered
                    ? () {}
                    : () {
                        final isCorrect = i == answerIndex;
                        _recordAnswerResult(exercise, isCorrect);
                        setState(() {
                          _selectedChoiceIndex = i;
                          _answered = true;
                          if (isCorrect) {
                            _answeredCorrectly = true;
                          } else {
                            _answeredCorrectly = false;
                            _recordMistake();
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
            Text(
              context.l10n.t('Listen and choose'),
              style: ExpressiveMetrics.titleMedium(context),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingXXL),
            Center(
              child: IconButton.filled(
                onPressed: () => unawaited(JapaneseTts.instance.speak(word.writing)),
                icon: const Icon(Icons.volume_up_rounded, size: 48),
                style: IconButton.styleFrom(
                  fixedSize: const Size(96, 96),
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                ),
              ),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingXXL),
            for (var i = 0; i < options.length; i++)
              _buildOptionTile(
                context: context,
                text: options[i],
                index: i,
                answerIndex: answerIndex,
                onTap: _answered
                    ? () {}
                    : () {
                        final isCorrect = i == answerIndex;
                        _recordAnswerResult(exercise, isCorrect);
                        setState(() {
                          _selectedChoiceIndex = i;
                          _answered = true;
                          if (isCorrect) {
                            _answeredCorrectly = true;
                          } else {
                            _answeredCorrectly = false;
                            _recordMistake();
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
            Text(
              context.l10n.t('Build the sentence'),
              style: ExpressiveMetrics.titleMedium(context),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingS),
            Text(
              sentence.en,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 16),
            ),
            if (_showRomaji) ...[
              const SizedBox(height: 4),
              Text(
                Romaji.toRomaji(sentence.ja),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: x.ink,
                ),
              ),
            ],
            const SizedBox(height: ExpressiveMetrics.spacingXXL),
            Container(
              padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
              constraints: const BoxConstraints(minHeight: 80),
              decoration: BoxDecoration(
                color: x.tile,
                border: Border.all(color: scheme.outlineVariant),
                borderRadius: ExpressiveMetrics.borderRadiusM,
              ),
              child: Wrap(
                spacing: ExpressiveMetrics.spacingS,
                runSpacing: ExpressiveMetrics.spacingS,
                children: [
                  for (final tile in _selectedSentenceTiles)
                    ActionChip(
                      label: Text(tile),
                      onPressed: _answered
                          ? null
                          : () {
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
            const SizedBox(height: ExpressiveMetrics.spacingXL),
            Wrap(
              spacing: ExpressiveMetrics.spacingS,
              runSpacing: ExpressiveMetrics.spacingS,
              children: [
                for (final tile in _availableSentenceTiles)
                  ActionChip(
                    label: Text(tile),
                    onPressed: _answered
                        ? null
                        : () {
                            Haptics.tap();
                            setState(() {
                              _availableSentenceTiles.remove(tile);
                              _selectedSentenceTiles.add(tile);
                              if (_selectedSentenceTiles.length == answer.length) {
                                final isCorrect = _selectedSentenceTiles.join(' ') == answer.join(' ');
                                _recordAnswerResult(exercise, isCorrect);
                                _answered = true;
                                if (isCorrect) {
                                  _answeredCorrectly = true;
                                } else {
                                  _answeredCorrectly = false;
                                  _recordMistake();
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
            Text(
              context.l10n.t('Fill in the blank'),
              style: ExpressiveMetrics.titleMedium(context),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingS),
            Text(
              sentence.en,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 16),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingXXL),
            Center(
              child: Column(
                children: [
                  Text(
                    display,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: x.ink,
                    ),
                  ),
                  if (_showRomaji) ...[
                    const SizedBox(height: 4),
                    Text(
                      Romaji.toRomaji(sentence.ja),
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
            const SizedBox(height: ExpressiveMetrics.spacingXXL),
            for (var i = 0; i < options.length; i++)
              _buildOptionTile(
                context: context,
                text: options[i],
                index: i,
                answerIndex: answerIndex,
                onTap: _answered
                    ? () {}
                    : () {
                        final isCorrect = i == answerIndex;
                        _recordAnswerResult(exercise, isCorrect);
                        setState(() {
                          _selectedChoiceIndex = i;
                          _answered = true;
                          if (isCorrect) {
                            _answeredCorrectly = true;
                          } else {
                            _answeredCorrectly = false;
                            _recordMistake();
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
            Text(
              context.l10n.t('Dialogue Practice'),
              style: ExpressiveMetrics.titleMedium(context),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingL),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingM),
                child: SizedBox(
                  width: double.infinity,
                  child: ExpressiveTile(
                    color: x.tile,
                    radius: ExpressiveMetrics.borderRadiusM,
                    onTap: () => unawaited(JapaneseTts.instance.speak(line.ja)),
                    child: Padding(
                      padding: const EdgeInsets.all(ExpressiveMetrics.spacingM),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${line.speaker}: ${line.ja}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: x.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (_showRomaji)
                            Text(
                              Romaji.toRomaji(line.ja),
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          const SizedBox(height: 2),
                          Text(
                            line.en,
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 14,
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
    for (final wordId in exercise.wordIds) {
      unawaited(widget.store.recordPathWordResult(wordId: wordId, correct: isCorrect));
    }
  }

  void _recordMistake() {
    _totalMistakes++;
    if (!_isRepeatRun) {
      _firstAttemptMistakes++;
      final ex = _currentExercise;
      if (ex != null && ex.graded) {
        _repeatQueue.add(ex);
      }
    }
  }

  void _onNext() {
    Haptics.tap();
    if (_currentIndex < _exercises.length - 1) {
      setState(() {
        _currentIndex++;
        _initExerciseState();
      });
    } else if (_repeatQueue.isNotEmpty) {
      setState(() {
        _isRepeatRun = true;
        _exercises.addAll(_repeatQueue);
        _repeatQueue.clear();
        _currentIndex++;
        _initExerciseState();
      });
    } else {
      unawaited(_completeLesson());
    }
  }

  Future<void> _completeLesson() async {
    final flashcardTitle = context.l10n.t('Path: {title}', {'title': widget.node.title});
    _elapsedTime = DateTime.now().difference(_startTime);
    _stars = PathProgress.starsForMistakes(_firstAttemptMistakes);

    await widget.store.completePathLesson(
      lessonId: widget.node.id,
      stars: _stars,
    );

    final words = widget.curriculum.wordsFor(widget.node);
    if (words.isNotEmpty) {
      await widget.store.savePathFlashcardSet(
        title: flashcardTitle,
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
    final wordsCount = widget.curriculum.wordsFor(widget.node).length;
    final minutes = _elapsedTime.inMinutes;
    final seconds = _elapsedTime.inSeconds % 60;
    final timeFormatted = '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        child: ResultView(
          title: context.l10n.t('Lesson Complete'),
          subtitle: widget.node.title,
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
          primaryActionLabel: context.l10n.t('Continue'),
          onPrimaryAction: widget.onBack,
          secondaryActionLabel: context.l10n.t('Repeat Lesson'),
          onSecondaryAction: () {
            setState(() {
              _currentIndex = 0;
              _firstAttemptMistakes = 0;
              _totalMistakes = 0;
              _stars = 3;
              _completed = false;
              _isRepeatRun = false;
              _repeatQueue.clear();
              _exercises = LessonBuilder.build(
                node: widget.node,
                words: widget.curriculum.wordsFor(widget.node),
                sentences: widget.curriculum.sentencesFor(widget.node),
                dialogue: widget.curriculum.dialogueFor(widget.node),
                knownWords: widget.curriculum.knownWordsBefore(widget.node),
                listeningAvailable: true,
              );
              _initExerciseState();
            });
          },
        ),
      ),
    );
  }
}
