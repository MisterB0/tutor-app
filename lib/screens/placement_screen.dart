import 'dart:async';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../kana/romaji.dart';
import '../l10n/app_localizations.dart';
import '../path/path_models.dart';
import '../path/placement.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/haptics.dart';
import '../util/japanese_tts.dart';
import '../widgets/expressive_components.dart';
import '../widgets/feedback_bar.dart';
import '../widgets/practice_frame.dart';

class PlacementScreen extends StatefulWidget {
  const PlacementScreen({
    required this.curriculum,
    required this.onCompleted,
    required this.onBack,
    super.key,
  });

  final PathCurriculum curriculum;
  final ValueChanged<PlacementResult> onCompleted;
  final VoidCallback onBack;

  @override
  State<PlacementScreen> createState() => _PlacementScreenState();
}

class _PlacementScreenState extends State<PlacementScreen> {
  int _step = 0; // 0: level, 1: interests, 2: quiz (if not beginner)
  PlacementLevel _selectedLevel = PlacementLevel.beginner;
  final Set<String> _interests = {};

  // Quiz state
  late final List<PlacementQuestion> _quizQuestions;
  late final List<int?> _answers;
  int _quizIndex = 0;
  int? _selectedOptionIndex;
  bool _answered = false;
  bool _leaveDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _quizQuestions = Placement.questions(widget.curriculum);
    _answers = List<int?>.filled(_quizQuestions.length, null);
  }

  /// The quiz is skipped for complete beginners and when no questions exist.
  int get _maxStep =>
      _selectedLevel == PlacementLevel.beginner || _quizQuestions.isEmpty
      ? 1
      : 2;

  /// Counts correct answers from the stored answer list, so revising an answer
  /// after navigating back can never double-count it.
  int get _correctAnswers {
    var correct = 0;
    for (var i = 0; i < _quizQuestions.length && i < _answers.length; i++) {
      if (_answers[i] == _quizQuestions[i].answerIndex) correct++;
    }
    return correct;
  }

  void _restoreQuizState() {
    if (_quizIndex < 0 || _quizIndex >= _answers.length) {
      _selectedOptionIndex = null;
      _answered = false;
      return;
    }
    _selectedOptionIndex = _answers[_quizIndex];
    _answered = _selectedOptionIndex != null;
  }

  bool get _hasProgress =>
      _step > 0 ||
      _interests.isNotEmpty ||
      _selectedLevel != PlacementLevel.beginner ||
      _answers.any((answer) => answer != null);

  void _onStepBack() {
    Haptics.tap();
    if (_step == 2 && _quizIndex > 0) {
      setState(() {
        _quizIndex--;
        _restoreQuizState();
      });
    } else if (_step > 0) {
      setState(() {
        _step--;
        if (_step == 2) _restoreQuizState();
      });
    } else {
      unawaited(_handleCloseRequested());
    }
  }

  Future<void> _handleCloseRequested() async {
    if (_leaveDialogOpen) return;
    if (!_hasProgress) {
      widget.onBack();
      return;
    }
    _leaveDialogOpen = true;
    try {
      final shouldLeave = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          shape: const RoundedRectangleBorder(
            borderRadius: ExpressiveMetrics.borderRadiusL,
          ),
          title: Text(dialogContext.l10n.t('Leave placement?')),
          content: Text(
            dialogContext.l10n.t('Your placement progress will be lost.'),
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
      _leaveDialogOpen = false;
    }
  }

  double get _progress {
    final totalSteps = _maxStep + 1;
    if (_step < 2) {
      return ((_step + 1) / totalSteps).clamp(0.0, 1.0);
    }
    final questionCount = _quizQuestions.isEmpty ? 1 : _quizQuestions.length;
    final quizProgress = (_quizIndex + 1) / questionCount;
    return ((2 + quizProgress) / totalSteps).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _onStepBack();
      },
      child: PracticeFrame(
        progress: _progress,
        onClose: () => unawaited(_handleCloseRequested()),
        title: context.l10n.t('Placement Test'),
        stepKey: ValueKey('step_${_step}_quiz_$_quizIndex'),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(ExpressiveMetrics.pageHorizontal),
          child: _step == 0
              ? _buildLevelStep(context)
              : _step == 1
              ? _buildInterestsStep(context)
              : _buildQuizStep(context),
        ),
        bottomBar: _buildBottomBar(context),
      ),
    );
  }

  Widget? _buildBottomBar(BuildContext context) {
    final l10n = context.l10n;
    if (_step < 2) {
      final scheme = Theme.of(context).colorScheme;
      final label = _step == _maxStep
          ? l10n.t('Finish')
          : l10n.t('Next');
      return Container(
        padding: EdgeInsets.fromLTRB(
          ExpressiveMetrics.pageHorizontal,
          ExpressiveMetrics.spacingM,
          ExpressiveMetrics.pageHorizontal,
          MediaQuery.of(context).padding.bottom + ExpressiveMetrics.spacingM,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: ExpressiveMetrics.minTouchTarget,
          ),
          child: FilledButton(
            onPressed: _onNext,
            style: FilledButton.styleFrom(
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              minimumSize: const Size.fromHeight(
                ExpressiveMetrics.minTouchTarget,
              ),
              shape: const RoundedRectangleBorder(
                borderRadius: ExpressiveMetrics.borderRadiusM,
              ),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      );
    }

    if (!_answered || _quizQuestions.isEmpty) {
      return null;
    }

    final q = _quizQuestions[_quizIndex];
    final isCorrect = _selectedOptionIndex == q.answerIndex;
    final isLastQuestion = _quizIndex == _quizQuestions.length - 1;
    final answerLabel = q.options[q.answerIndex];

    return FeedbackBar(
      isCorrect: isCorrect,
      correctAnswerTitle: isCorrect
          ? null
          : l10n.t('Correct answer: {answer}', {'answer': answerLabel}),
      buttonText: isLastQuestion ? l10n.t('Finish') : l10n.t('Continue'),
      onContinue: _onNext,
    );
  }

  Widget _buildLevelStep(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final x = ExpressiveColors.of(context);
    final l10n = context.l10n;
    final levels = [
      (
        PlacementLevel.beginner,
        'Complete beginner',
        'Starting with Hiragana',
        Icons.spa_outlined,
      ),
      (
        PlacementLevel.kana,
        'I know Kana',
        'Hiragana & Katakana mastered',
        Icons.abc_outlined,
      ),
      (
        PlacementLevel.basics,
        'Know basics',
        'Greetings & self-introduction',
        Icons.chat_bubble_outline,
      ),
      (
        PlacementLevel.advanced,
        'Already experienced',
        'Numbers, food & everyday verbs',
        Icons.auto_awesome_outlined,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.t('Where would you like to start?'),
          style: ExpressiveMetrics.titleLarge(context),
        ),
        const SizedBox(height: ExpressiveMetrics.spacingS),
        Text(
          l10n.t(
            'Choose your current Japanese level to tailor your path.',
          ),
          style: ExpressiveMetrics.bodyMedium(context),
        ),
        const SizedBox(height: ExpressiveMetrics.spacingXL),
        for (final (index, item) in levels.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingM),
            child: StaggeredEntrance(
              index: index,
              child: ExpressiveTile(
                color: _selectedLevel == item.$1
                    ? scheme.primaryContainer
                    : x.tile,
                radius: ExpressiveMetrics.borderRadiusL,
                padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
                selected: _selectedLevel == item.$1,
                onTap: () {
                  Haptics.tap();
                  setState(() => _selectedLevel = item.$1);
                },
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: _selectedLevel == item.$1
                            ? scheme.primary.withValues(alpha: 0.15)
                            : scheme.surfaceContainerHighest,
                        borderRadius: ExpressiveMetrics.borderRadiusM,
                      ),
                      child: Icon(
                        item.$4,
                        color: _selectedLevel == item.$1
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: ExpressiveMetrics.spacingL),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.t(item.$2),
                            style: TextStyle(
                              color: _selectedLevel == item.$1
                                  ? scheme.onPrimaryContainer
                                  : x.ink,
                              fontSize: 17,
                              height: 1.25,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: ExpressiveMetrics.spacingXS),
                          Text(
                            l10n.t(item.$3),
                            style: TextStyle(
                              color: _selectedLevel == item.$1
                                  ? scheme.onPrimaryContainer.withValues(
                                      alpha: 0.78,
                                    )
                                  : scheme.onSurfaceVariant,
                              fontSize: 13,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_selectedLevel == item.$1) ...[
                      const SizedBox(width: ExpressiveMetrics.spacingS),
                      Icon(
                        Icons.check_circle_rounded,
                        color: scheme.primary,
                        size: 26,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildInterestsStep(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final x = ExpressiveColors.of(context);
    final l10n = context.l10n;
    final icons = {
      'travel': Icons.flight_takeoff_rounded,
      'anime': Icons.movie_outlined,
      'food': Icons.restaurant_rounded,
      'work': Icons.work_outline_rounded,
      'games': Icons.sports_esports_outlined,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.t('What are your interests?'),
          style: ExpressiveMetrics.titleLarge(context),
        ),
        const SizedBox(height: ExpressiveMetrics.spacingS),
        Text(
          l10n.t(
            'Select topics to personalize your learning experience and sentences.',
          ),
          style: ExpressiveMetrics.bodyMedium(context),
        ),
        const SizedBox(height: ExpressiveMetrics.spacingXL),
        Wrap(
          spacing: ExpressiveMetrics.spacingM,
          runSpacing: ExpressiveMetrics.spacingM,
          children: Placement.interestIds.map((id) {
            final selected = _interests.contains(id);
            final label = Placement.interestKeys[id] ?? id;
            final icon = icons[id] ?? Icons.star_outline;
            return ChoiceChip(
              selected: selected,
              showCheckmark: false,
              avatar: Icon(
                icon,
                size: 18,
                color: selected ? scheme.onPrimary : scheme.primary,
              ),
              label: Text(
                l10n.t(label),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: selected ? scheme.onPrimary : x.ink,
                ),
              ),
              selectedColor: scheme.primary,
              backgroundColor: x.tile,
              padding: const EdgeInsets.symmetric(
                horizontal: ExpressiveMetrics.spacingS,
                vertical: ExpressiveMetrics.spacingM,
              ),
              shape: const StadiumBorder(side: BorderSide.none),
              onSelected: (value) {
                Haptics.tap();
                setState(() {
                  if (value) {
                    _interests.add(id);
                  } else {
                    _interests.remove(id);
                  }
                });
              },
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildQuizStep(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final x = ExpressiveColors.of(context);
    final l10n = context.l10n;
    if (_quizQuestions.isEmpty) {
      return Text(l10n.t('No placement questions available.'));
    }
    final q = _quizQuestions[_quizIndex];
    final readingSource = q.hint != null && q.hint!.isNotEmpty
        ? q.hint!
        : q.prompt;
    final romajiPrompt = Romaji.toRomaji(readingSource);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.t('Placement Check'),
          style: ExpressiveMetrics.titleLarge(context),
        ),
        const SizedBox(height: ExpressiveMetrics.spacingS),
        Text(
          l10n.t('Question {current} of {total}', {
            'current': _quizIndex + 1,
            'total': _quizQuestions.length,
          }),
          style: ExpressiveMetrics.bodyMedium(context),
        ),
        const SizedBox(height: ExpressiveMetrics.spacingXL),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(ExpressiveMetrics.spacingXL),
          decoration: BoxDecoration(
            color: x.tile,
            borderRadius: ExpressiveMetrics.borderRadiusXL,
          ),
          child: Column(
            children: [
              Text(
                l10n.t('Translate or identify'),
                textAlign: TextAlign.center,
                style: ExpressiveMetrics.subtitle(context),
              ),
              const SizedBox(height: ExpressiveMetrics.spacingM),
              Text(
                q.prompt,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: x.ink,
                  fontSize: 36,
                  height: 1.2,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (romajiPrompt.isNotEmpty && romajiPrompt != q.prompt) ...[
                const SizedBox(height: ExpressiveMetrics.spacingXS),
                Text(
                  romajiPrompt,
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
        for (var i = 0; i < q.options.length; i++)
          _buildOptionTile(context, q, i),
      ],
    );
  }

  Widget _buildOptionTile(BuildContext context, PlacementQuestion q, int index) {
    final x = ExpressiveColors.of(context);
    final scheme = Theme.of(context).colorScheme;

    final isSelected = _selectedOptionIndex == index;
    final isCorrect = index == q.answerIndex;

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

    final badgeBackground = fgColor == x.ink
        ? scheme.surfaceContainerHighest
        : fgColor.withValues(alpha: 0.14);

    return Padding(
      padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingM),
      child: ExpressiveTile(
        color: bgColor,
        radius: ExpressiveMetrics.borderRadiusL,
        padding: const EdgeInsets.symmetric(
          horizontal: ExpressiveMetrics.spacingL,
          vertical: ExpressiveMetrics.spacingL,
        ),
        selected: _answered ? isSelected : null,
        onTap: _answered ? null : () => _answerOption(q, index),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: badgeBackground,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                String.fromCharCode(65 + index),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: fgColor,
                ),
              ),
            ),
            const SizedBox(width: ExpressiveMetrics.spacingL),
            Expanded(
              child: Text(
                q.options[index],
                style: TextStyle(
                  color: fgColor,
                  fontSize: 17,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (icon != null) ...[
              const SizedBox(width: ExpressiveMetrics.spacingS),
              icon,
            ],
          ],
        ),
      ),
    );
  }

  void _answerOption(PlacementQuestion q, int index) {
    if (_answered) return;
    Haptics.tap();
    final text = q.options[index];
    if (JapaneseTts.containsJapanese(text)) {
      unawaited(JapaneseTts.instance.speak(text));
    }
    setState(() {
      _answers[_quizIndex] = index;
      _selectedOptionIndex = index;
      _answered = true;
    });
  }

  void _onNext() {
    Haptics.tap();
    if (_step < _maxStep) {
      setState(() {
        _step++;
        if (_step == 2) _restoreQuizState();
      });
      return;
    }
    if (_step == 2) {
      if (!_answered) return;
      if (_quizIndex < _quizQuestions.length - 1) {
        setState(() {
          _quizIndex++;
          _restoreQuizState();
        });
        return;
      }
    }
    final usedQuiz =
        _selectedLevel != PlacementLevel.beginner && _quizQuestions.isNotEmpty;
    final result = Placement.result(
      curriculum: widget.curriculum,
      selfLevel: _selectedLevel,
      interests: _interests.toList(growable: false),
      correct: usedQuiz ? _correctAnswers : 0,
      total: usedQuiz ? _quizQuestions.length : 0,
    );
    widget.onCompleted(result);
  }
}
