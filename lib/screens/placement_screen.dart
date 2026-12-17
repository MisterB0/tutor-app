// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../path/path_models.dart';
import '../path/placement.dart';
import '../theme/app_theme.dart';
import '../util/haptics.dart';
import '../widgets/expressive_components.dart';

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

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    final totalSteps = _selectedLevel == PlacementLevel.beginner ? 2 : 3;

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _onBack,
        ),
        title: Text(
          context.l10n.t('Learning Path Setup'),
          style: TextStyle(color: x.ink, fontWeight: FontWeight.w800, fontSize: 18),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: (_step + 1) / totalSteps,
                  minHeight: 6,
                  backgroundColor: scheme.surfaceContainerHighest,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: 28),
              Expanded(
                child: SingleChildScrollView(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: KeyedSubtree(
                      key: ValueKey(_step),
                      child: _step == 0
                          ? _buildLevelStep(context)
                          : _step == 1
                          ? _buildInterestsStep(context)
                          : _buildQuizStep(context),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _onNext,
                style: expressivePrimaryButton(context),
                child: Text(
                  (_step == _maxStep)
                      ? context.l10n.t('Finish')
                      : _step == 2 && !_answered
                      ? context.l10n.t('Continue')
                      : context.l10n.t('Next'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLevelStep(BuildContext context) {
    final scheme = context.scheme;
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
          style: TextStyle(color: x.ink, fontSize: 26, fontWeight: FontWeight.w800, height: 1.2),
        ),
        const SizedBox(height: 8),
        Text(
          context.l10n.t('Choose your current Japanese level to tailor your path.'),
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 15, height: 1.4),
        ),
        const SizedBox(height: 24),
        for (final (index, item) in levels.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: StaggeredEntrance(
              index: index,
              child: ExpressiveTile(
                color: _selectedLevel == item.$1 ? scheme.primaryContainer : x.tile,
                radius: BorderRadius.circular(22),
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
                        color: _selectedLevel == item.$1 ? scheme.primary.withValues(alpha: 0.15) : scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        item.$4,
                        color: _selectedLevel == item.$1 ? scheme.primary : scheme.onSurfaceVariant,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 16),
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
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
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
    final scheme = context.scheme;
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
          style: TextStyle(color: x.ink, fontSize: 26, fontWeight: FontWeight.w800, height: 1.2),
        ),
        const SizedBox(height: 8),
        Text(
          context.l10n.t('Select topics to personalize your learning experience and sentences.'),
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 15, height: 1.4),
        ),
        const SizedBox(height: 28),
        Wrap(
          spacing: 12,
          runSpacing: 14,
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
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    if (_quizQuestions.isEmpty) {
      return Text(context.l10n.t('No placement questions available.'));
    }
    final q = _quizQuestions[_quizIndex];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.t('Placement Check'),
          style: TextStyle(color: x.ink, fontSize: 26, fontWeight: FontWeight.w800, height: 1.2),
        ),
        const SizedBox(height: 8),
        Text(
          context.l10n.t('Question {current} of {total}', {'current': _quizIndex + 1, 'total': _quizQuestions.length}),
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 15),
        ),
        const SizedBox(height: 36),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              Text(
                context.l10n.t('Translate or identify'),
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 0.5),
              ),
              const SizedBox(height: 12),
              Text(
                q.prompt,
                textAlign: TextAlign.center,
                style: TextStyle(color: x.ink, fontSize: 42, fontWeight: FontWeight.w900),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        for (var i = 0; i < q.options.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ExpressiveTile(
              color: _selectedOptionIndex == i
                  ? (_answered && i == q.answerIndex ? Colors.green.shade100 : Colors.red.shade100)
                  : x.tile,
              radius: BorderRadius.circular(18),
              padding: const EdgeInsets.all(18),
              onTap: _answered
                  ? () {}
                  : () {
                      Haptics.tap();
                      setState(() {
                        _selectedOptionIndex = i;
                        _answered = true;
                        if (i == q.answerIndex) {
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
                      String.fromCharCode(65 + i),
                      style: TextStyle(fontWeight: FontWeight.w800, color: x.ink),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      q.options[i],
                      style: TextStyle(color: x.ink, fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (_answered && i == q.answerIndex)
                    const Icon(Icons.check_circle_rounded, color: Colors.green, size: 24),
                  if (_answered && _selectedOptionIndex == i && i != q.answerIndex)
                    const Icon(Icons.cancel_rounded, color: Colors.red, size: 24),
                ],
              ),
            ),
          ),
      ],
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
