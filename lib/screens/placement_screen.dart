// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../kana/romaji.dart';
import '../l10n/app_localizations.dart';
import '../path/path_models.dart';
import '../path/placement.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/haptics.dart';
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
  late final List<PlacementQuestion> _quizQuestions = Placement.questions(widget.curriculum);
  int _quizIndex = 0;
  int _correctAnswers = 0;
  int? _selectedOptionIndex;
  bool _answered = false;

  int get _maxStep => _selectedLevel == PlacementLevel.beginner ? 1 : 2;

  void _onBack() {
    Haptics.tap();
    if (_step == 2 && _quizIndex > 0) {
      setState(() {
        _quizIndex--;
        _selectedOptionIndex = null;
        _answered = false;
      });
    } else if (_step > 0) {
      setState(() {
        _step--;
        if (_step == 2) {
          _quizIndex = _quizQuestions.length - 1;
        }
      });
    } else {
      widget.onBack();
    }
  }

  double get _progress {
    final totalSteps = _selectedLevel == PlacementLevel.beginner ? 2 : 3;
    if (_step < 2) {
      return ((_step + 1) / totalSteps).clamp(0.0, 1.0);
    }
    final quizProgress = (_quizIndex + 1) / (_quizQuestions.isEmpty ? 1 : _quizQuestions.length);
    return (2.0 / 3.0 + (1.0 / 3.0) * quizProgress).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return PracticeFrame(
      progress: _progress,
      onClose: _onBack,
      title: context.l10n.t('Placement Test'),
      stepKey: ValueKey('step_${_step}_quiz_$_quizIndex'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
        child: _step == 0
            ? _buildLevelStep(context)
            : _step == 1
                ? _buildInterestsStep(context)
                : _buildQuizStep(context),
      ),
      bottomBar: _buildBottomBar(context),
    );
  }

  Widget? _buildBottomBar(BuildContext context) {
    if (_step < 2) {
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
            onPressed: _onNext,
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              shape: const RoundedRectangleBorder(
                borderRadius: ExpressiveMetrics.borderRadiusM,
              ),
            ),
            child: Text(
              _step == _maxStep ? context.l10n.t('Finish') : context.l10n.t('Next'),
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

    return FeedbackBar(
      isCorrect: isCorrect,
      correctAnswerTitle: isCorrect ? null : 'Richtige Antwort: ${q.options[q.answerIndex]}',
      buttonText: isLastQuestion ? context.l10n.t('Finish') : context.l10n.t('Continue'),
      onContinue: _onNext,
    );
  }

  Widget _buildLevelStep(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final x = ExpressiveColors.of(context);
    final levels = [
      (PlacementLevel.beginner, 'Complete beginner', 'Starting with Hiragana', Icons.spa_outlined),
      (PlacementLevel.kana, 'I know Kana', 'Hiragana & Katakana mastered', Icons.abc_outlined),
      (PlacementLevel.basics, 'Know basics', 'Greetings & self-introduction', Icons.chat_bubble_outline),
      (PlacementLevel.advanced, 'Already experienced', 'Numbers, food & everyday verbs', Icons.auto_awesome_outlined),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.t('Where would you like to start?'),
          style: ExpressiveMetrics.titleLarge(context),
        ),
        const SizedBox(height: ExpressiveMetrics.spacingS),
        Text(
          context.l10n.t('Choose your current Japanese level to tailor your path.'),
          style: ExpressiveMetrics.bodyMedium(context),
        ),
        const SizedBox(height: ExpressiveMetrics.spacingXL),
        for (final (index, item) in levels.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingM),
            child: StaggeredEntrance(
              index: index,
              child: ExpressiveTile(
                color: _selectedLevel == item.$1 ? scheme.primaryContainer : x.tile,
                radius: ExpressiveMetrics.borderRadiusL,
                padding: const EdgeInsets.all(18),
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
                        color: _selectedLevel == item.$1 ? scheme.primary : scheme.onSurfaceVariant,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: ExpressiveMetrics.spacingL),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.t(item.$2),
                            style: TextStyle(
                              color: _selectedLevel == item.$1 ? scheme.onPrimaryContainer : x.ink,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            context.l10n.t(item.$3),
                            style: ExpressiveMetrics.subtitle(context),
                          ),
                        ],
                      ),
                    ),
                    if (_selectedLevel == item.$1)
                      Icon(Icons.check_circle_rounded, color: scheme.primary, size: 26),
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
          context.l10n.t('What are your interests?'),
          style: ExpressiveMetrics.titleLarge(context),
        ),
        const SizedBox(height: ExpressiveMetrics.spacingS),
        Text(
          context.l10n.t('Select topics to personalize your learning experience and sentences.'),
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
              avatar: Icon(icon, size: 18, color: selected ? scheme.onPrimary : scheme.primary),
              label: Text(
                context.l10n.t(label),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: selected ? scheme.onPrimary : x.ink,
                ),
              ),
              selectedColor: scheme.primary,
              backgroundColor: x.tile,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
    if (_quizQuestions.isEmpty) {
      return Text(context.l10n.t('No placement questions available.'));
    }
    final q = _quizQuestions[_quizIndex];
    final romajiPrompt = Romaji.toRomaji(q.prompt);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.t('Placement Check'),
          style: ExpressiveMetrics.titleLarge(context),
        ),
        const SizedBox(height: ExpressiveMetrics.spacingS),
        Text(
          context.l10n.t('Question {current} of {total}', {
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
                context.l10n.t('Translate or identify'),
                style: ExpressiveMetrics.subtitle(context),
              ),
              const SizedBox(height: ExpressiveMetrics.spacingM),
              Text(
                q.prompt,
                textAlign: TextAlign.center,
                style: TextStyle(color: x.ink, fontSize: 36, fontWeight: FontWeight.w900),
              ),
              if (romajiPrompt.isNotEmpty && romajiPrompt != q.prompt) ...[
                const SizedBox(height: 4),
                Text(
                  romajiPrompt,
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
        icon = Icon(Icons.check_circle_outline_rounded, color: x.success, size: 24);
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingM),
      child: ExpressiveTile(
        color: bgColor,
        radius: ExpressiveMetrics.borderRadiusM,
        padding: const EdgeInsets.all(18),
        onTap: _answered
            ? () {}
            : () {
                Haptics.tap();
                setState(() {
                  _selectedOptionIndex = index;
                  _answered = true;
                  if (index == q.answerIndex) {
                    _correctAnswers++;
                  }
                });
              },
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                String.fromCharCode(65 + index),
                style: TextStyle(fontWeight: FontWeight.w800, color: x.ink),
              ),
            ),
            const SizedBox(width: ExpressiveMetrics.spacingL),
            Expanded(
              child: Text(
                q.options[index],
                style: TextStyle(color: fgColor, fontSize: 17, fontWeight: FontWeight.w700),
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

  void _onNext() {
    Haptics.tap();
    if (_step < _maxStep) {
      setState(() => _step++);
    } else {
      if (_step == 2 && _answered && _quizIndex < _quizQuestions.length - 1) {
        setState(() {
          _quizIndex++;
          _selectedOptionIndex = null;
          _answered = false;
        });
        return;
      }
      final correct = _selectedLevel == PlacementLevel.beginner ? 0 : _correctAnswers;
      final total = _selectedLevel == PlacementLevel.beginner ? 0 : _quizQuestions.length;
      final result = Placement.result(
        curriculum: widget.curriculum,
        selfLevel: _selectedLevel,
        interests: _interests.toList(growable: false),
        correct: correct,
        total: total,
      );
      widget.onCompleted(result);
    }
  }
}
