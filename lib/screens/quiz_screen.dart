import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../study/korean_words.dart';
import '../study/learning_language.dart';
import '../study/progress.dart';
import '../data/local_learning_store.dart';
import '../kana/hangul_composer.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../util/answer_sound.dart';
import '../util/haptics.dart';
import '../util/japanese_tts.dart';
import '../widgets/edge_bleed.dart';
import '../widgets/expressive_components.dart';
import '../widgets/expressive_progress.dart';
import '../widgets/hangul_builder.dart';
import '../widgets/hangul_letter.dart';
import '../widgets/page_morph.dart';
import '../widgets/quiz_widgets.dart';

/// Quiz experience in the style of Material 3 Expressive. All colours come
/// from the active theme, so it follows the selected theme and the device's
/// light/dark setting.
///
/// Flow: quiz list -> quiz detail (best score) -> session -> summary. Answer
/// options are shuffled for every run, and finished runs are stored so the
/// list and the detail page can show progress.
class QuizScreen extends StatefulWidget {
  const QuizScreen({
    required this.store,
    required this.onBack,
    this.initialSetId,
    super.key,
  });

  final LocalLearningStore store;
  final VoidCallback onBack;
  final String? initialSetId;

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizItem {
  const _QuizItem({
    required this.question,
    required this.options,
    required this.answerIndex,
    this.explanation = '',
    this.build = false,
  });

  final String question;
  final List<String> options;
  final int answerIndex;
  final String explanation;

  /// The answer is put together from its Korean letters instead of chosen.
  final bool build;

  String get answer => options[answerIndex];
}

class _Mistake {
  const _Mistake({required this.item, required this.answer});
  final _QuizItem item;
  final String answer;
}

enum _Phase { list, detail, session, summary }

class _QuizScreenState extends State<QuizScreen> {
  final math.Random _random = math.Random();

  List<Map<String, Object?>> _sets = [];
  bool _loading = true;
  _Phase _phase = _Phase.list;

  Map<String, Object?>? _set;
  List<_QuizItem> _questions = [];
  bool _shuffleQuestions = false;

  List<_QuizItem> _queue = [];
  int _index = 0;
  int _correct = 0;
  int? _selected;

  /// The word put together so far in a building question, once it is full.
  String? _built;
  bool _checked = false;
  final List<_Mistake> _mistakes = [];
  double? _previousBest;
  bool _newBest = false;

  /// False for a round of building words, which is no stored quiz.
  bool _fullRun = true;

  ColorScheme get _scheme => Theme.of(context).colorScheme;
  ExpressiveColors get _x => ExpressiveColors.of(context);

  @override
  void initState() {
    super.initState();
    _init();
  }

  // ---------------------------------------------------------------- data

  static int _count(Object? value) => (value as num?)?.toInt() ?? 0;

  static double? _ratioOf(Object? value) => (value as num?)?.toDouble();

  Future<void> _init() async {
    await _loadSets();
    final id = widget.initialSetId;
    if (id == null || !mounted) return;
    final match = _sets.where((item) => item['id'] == id).firstOrNull;
    if (match != null) await _openSet(match);
  }

  Future<void> _loadSets() async {
    try {
      final sets = await widget.store.getQuizSets();
      if (!mounted) return;
      setState(() {
        _sets = sets;
        _loading = false;
        final openId = _set?['id'];
        if (openId != null) {
          _set = sets.where((s) => s['id'] == openId).firstOrNull ?? _set;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  _QuizItem? _parseItem(Map<String, Object?> row, {required bool build}) {
    final raw = row['options'];
    final options = raw is List ? raw.map((e) => '$e').toList() : <String>[];
    final answer = _count(row['answer_index']);
    if (options.length < 2 || answer < 0 || answer >= options.length) {
      return null;
    }
    return _QuizItem(
      question: '${row['question'] ?? ''}',
      options: options,
      answerIndex: answer,
      explanation: '${row['explanation'] ?? ''}'.trim(),
      build: build && _buildable(options[answer]),
    );
  }

  static bool get _korean =>
      LearningLanguage.current == LearningLanguage.korean;

  /// Longer words need a second row, which pushes the letters off the screen.
  static bool _buildable(String word) =>
      _korean &&
      isHangulWord(word) &&
      word.length <= 3 &&
      // Two letters fit in one way only.
      word.split('').expand(hangulLetters).length > 2;

  static const _roundLength = 8;

  /// A round of building words: first the ones already met on the path, then
  /// the next ones of the course.
  Future<void> _startBuilding() async {
    final words = await loadKoreanWords(context.l10n.language);
    final met = await widget.store.getPathWordStats();
    if (!mounted) return;
    final seen = <String>{};
    final fitting = [
      for (final word in words)
        if (_buildable(word.writing) && seen.add(word.writing)) word,
    ];
    final round = [
      ...fitting.where((word) => met.containsKey(word.id)).toList()
        ..shuffle(_random),
      ...fitting.where((word) => !met.containsKey(word.id)),
    ].take(_roundLength);
    _set = null;
    _fullRun = false;
    _questions = [
      for (final word in round)
        _QuizItem(
          question: word.meaning,
          options: [word.writing],
          answerIndex: 0,
          explanation: word.reading,
          build: true,
        ),
    ]..shuffle(_random);
    await _startSession();
  }

  Future<void> _openSet(Map<String, Object?> item) async {
    final id = item['id'] as String?;
    if (id == null) return;
    final rows = await widget.store.getQuizQuestions(id);
    if (!mounted) return;
    final parsed = [
      // Every second question, so choosing and building take turns.
      for (final (index, row) in rows.indexed)
        ?_parseItem(row, build: index.isOdd),
    ];
    if (parsed.length < 2) return;
    setState(() {
      _questions = parsed;
      _phase = _Phase.detail;
      _set = item;
      _fullRun = true;
      _previousBest = _ratioOf(item['best_ratio']);
    });
  }

  Future<void> _speakOption(String text) async {
    if (!JapaneseTts.containsJapanese(text)) return;
    await JapaneseTts.instance.speak(text);
  }

  Future<void> _startSession() async {
    var items = List<_QuizItem>.from(_questions);
    if (_shuffleQuestions) items.shuffle(_random);
    setState(() {
      _queue = items;
      _index = 0;
      _correct = 0;
      _selected = null;
      _built = null;
      _checked = false;
      _mistakes.clear();
      _phase = _Phase.session;
    });
  }

  void _select(int option) {
    if (_checked) return;
    Haptics.tap();
    setState(() => _selected = option);
  }

  /// What was answered so far, chosen or built.
  String? get _answer {
    final item = _queue[_index];
    if (item.build) return _built;
    return _selected == null ? null : item.options[_selected!];
  }

  bool get _isRight {
    final item = _queue[_index];
    return item.build
        ? _built == item.answer
        : _selected == item.answerIndex;
  }

  void _check() {
    final answer = _answer;
    if (answer == null) return;
    Haptics.tap();
    final item = _queue[_index];
    final isCorrect = _isRight;
    if (item.build) unawaited(JapaneseTts.instance.speak(item.answer));
    AnswerSound.play(isCorrect);
    setState(() {
      _checked = true;
      if (isCorrect) {
        _correct++;
      } else {
        _mistakes.add(_Mistake(item: item, answer: answer));
      }
    });
  }

  void _next() {
    if (!_checked) return;
    if (_index + 1 >= _queue.length) {
      _finish();
      return;
    }
    setState(() {
      _index++;
      _selected = null;
      _built = null;
      _checked = false;
    });
  }

  Future<void> _finish() async {
    unawaited(widget.store.recordLearningActivity());
    unawaited(widget.store.addXp(Xp.quiz + _correct * Xp.quizAnswer));
    final total = _queue.length;
    final ratio = total == 0 ? 0.0 : _correct / total;
    final previous = _previousBest;
    setState(() {
      _newBest = _fullRun && previous != null && ratio > previous + 1e-9;
      _phase = _Phase.summary;
    });
    final id = _set?['id'] as String?;
    if (_fullRun && id != null) {
      try {
        await widget.store.saveQuizAttempt(
          setId: id,
          score: _correct,
          total: total,
        );
      } catch (_) {
        // The result screen still works without a stored attempt.
      }
      await _loadSets();
    }
  }

  void _back() {
    switch (_phase) {
      case _Phase.list:
        widget.onBack();
      case _Phase.detail:
        setState(() {
          _phase = _Phase.list;
          _set = null;
        });
        _loadSets();
      case _Phase.session:
      case _Phase.summary:
        setState(() => _phase = _fullRun ? _Phase.detail : _Phase.list);
        _loadSets();
    }
  }

  // --------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    return ColoredBox(
      color: _scheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(17, 8, 17, 12),
        child: Column(
          children: [
            Row(
              children: [
                ExpressiveRoundButton(
                  icon: _phase == _Phase.list
                      ? Icons.close_rounded
                      : Icons.arrow_back_rounded,
                  tooltip: _phase == _Phase.list
                      ? context.l10n.t('Close')
                      : context.l10n.t('Back'),
                  onPressed: _back,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: PageMorph(
                direction: _phase == _Phase.list ? -1 : 1,
                fadeOutgoing: true,
                child: KeyedSubtree(
                  key: ValueKey(_phase),
                  child: RepaintBoundary(child: _body()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    switch (_phase) {
      case _Phase.list:
        return _listBody();
      case _Phase.detail:
        return _detailBody();
      case _Phase.session:
        return _sessionBody();
      case _Phase.summary:
        return _summaryBody();
    }
  }

  // ---------------------------------------------------------------- list

  Widget _listBody() {
    final scheme = _scheme;
    if (_loading) {
      return Center(child: CircularProgressIndicator(color: scheme.primary));
    }
    if (_sets.isEmpty) {
      return Column(
        children: [
          if (_korean) _buildCard(),
          Expanded(child: _emptyState()),
        ],
      );
    }

    var questions = 0;
    var attempted = 0;
    var bestSum = 0.0;
    for (final item in _sets) {
      questions += _count(item['question_count']);
      final best = _ratioOf(item['best_ratio']);
      if (best != null) {
        attempted++;
        bestSum += best;
      }
    }
    final average = attempted == 0 ? 0.0 : bestSum / attempted;

    return EdgeBleed(
      gap: 12,
      builder: (context, bottom) => ListView(
        padding: EdgeInsets.only(top: 4, bottom: 16 + bottom),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              context.l10n.t('Your quizzes'),
              style: expressiveHeadline(context, size: 32),
            ),
          ),
          const SizedBox(height: 12),
          if (_korean) ...[_buildCard(), const SizedBox(height: 12)],
          Row(
            children: [
              Expanded(
                child: ExpressiveStatTile(
                  icon: Icons.quiz_rounded,
                  value: questions,
                  label: context.l10n.t('Questions'),
                  background: _x.tileAlt,
                  foreground: _x.ink,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ExpressiveStatTile(
                  icon: Icons.trending_up_rounded,
                  value: (average * 100).round(),
                  suffix: '%',
                  label: context.l10n.t('Average best'),
                  background: _x.tile,
                  foreground: _x.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (attempted > 0) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                context.l10n.t('Average best score: {score}%', {
                  'score': (average * 100).round(),
                }),
                style: TextStyle(
                  color: _scheme.onSurfaceVariant,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          ..._sets.map((item) {
            final best = _ratioOf(item['best_ratio']);
            final last = _ratioOf(item['last_ratio']);
            final attempts = _count(item['attempt_count']);
            final total = _count(item['question_count']);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Dismissible(
                key: ValueKey(item['id']),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  decoration: BoxDecoration(
                    color: _scheme.error,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(Icons.delete_outline, color: _scheme.onError),
                ),
                confirmDismiss: (direction) async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: Text(context.l10n.t('Delete quiz?')),
                      content: Text(
                        context.l10n.t(
                          'This quiz and its results will be removed.',
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: Text(context.l10n.t('Cancel')),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: Text(context.l10n.t('Delete')),
                        ),
                      ],
                    ),
                  );
                  return confirmed == true;
                },
                onDismissed: (_) async {
                  if (item['id'] != null) {
                    await widget.store.deleteQuizSet(item['id'] as String);
                    _loadSets();
                  }
                },
                child: _buildQuizTile(
                  item: item,
                  best: best,
                  last: last,
                  attempts: attempts,
                  total: total,
                  onTap: () => _openSet(item),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- detail

  Widget _detailBody() {
    final item = _set;
    if (item == null) return const SizedBox.shrink();
    final scheme = _scheme;
    final x = _x;
    final best = _ratioOf(item['best_ratio']);
    final last = _ratioOf(item['last_ratio']);
    final attempts = _count(item['attempt_count']);
    final total = _questions.length;

    return EdgeBleed(
      gap: 12,
      builder: (context, bottom) => ListView(
        padding: EdgeInsets.only(top: 4, bottom: 16 + bottom),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '${item['title'] ?? context.l10n.t('Quiz')}',
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: expressiveHeadline(
                context,
                size: 28,
              ).copyWith(height: 1.1),
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: ProgressRing(
              value: best ?? 0,
              size: 190,
              strokeWidth: 20,
              color: scheme.primary,
              trackColor: scheme.primary.withValues(alpha: 0.15),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    best == null ? '–' : '${(best * 100).round()}%',
                    style: TextStyle(
                      color: scheme.primary,
                      fontSize: 46,
                      height: 1,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    best == null
                        ? context.l10n.t('not taken yet')
                        : context.l10n.t('best score'),
                    style: TextStyle(
                      color: scheme.primary.withValues(alpha: 0.75),
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: ExpressiveStatTile(
                  icon: Icons.history_rounded,
                  value: ((last ?? 0) * 100).round(),
                  suffix: '%',
                  placeholder: last == null ? '–' : null,
                  label: context.l10n.t('Last score'),
                  background: x.tileAlt,
                  foreground: x.ink,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ExpressiveStatTile(
                  icon: Icons.repeat_rounded,
                  value: attempts,
                  label: context.l10n.t('Attempts'),
                  background: x.tile,
                  foreground: x.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Align(
            child: FilterChip(
              avatar: Icon(
                Icons.shuffle_rounded,
                size: 18,
                color: _shuffleQuestions ? scheme.onPrimary : scheme.primary,
              ),
              label: Text(context.l10n.t('Shuffle questions')),
              selected: _shuffleQuestions,
              showCheckmark: false,
              onSelected: (value) => setState(() => _shuffleQuestions = value),
              shape: const StadiumBorder(),
              side: BorderSide.none,
              backgroundColor: x.tile,
              selectedColor: scheme.primary,
              labelStyle: TextStyle(
                color: _shuffleQuestions ? scheme.onPrimary : scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 18),
          if (total == 0)
            Text(
              context.l10n.t('This quiz has no valid questions.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 15),
            )
          else
            FilledButton.icon(
              onPressed: _startSession,
              icon: const Icon(Icons.play_arrow_rounded, size: 28),
              label: Text(
                context.l10n.t(
                  attempts == 0
                      ? 'Start quiz · {questions}'
                      : 'Take quiz again · {questions}',
                  {
                    'questions': context.l10n.count(
                      '{count} question',
                      '{count} questions',
                      total,
                    ),
                  },
                ),
              ),
              style: expressivePrimaryButton(context),
            ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- session

  Widget _sessionBody() {
    final scheme = _scheme;
    final x = _x;
    final item = _queue[_index];
    final isLast = _index + 1 >= _queue.length;
    final answered = _index + (_checked ? 1 : 0);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          children: [
            // Fixed header: progress + score chips
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: WavyProgressIndicator(
                          value: answered / _queue.length,
                          color: scheme.primary,
                          trackColor: scheme.primary.withValues(alpha: 0.18),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${_index + 1} / ${_queue.length}',
                        style: TextStyle(
                          color: scheme.primary,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      ExpressiveMiniChip(
                        icon: Icons.check_rounded,
                        value: _correct,
                        foreground: x.know,
                        background: x.knowContainer,
                      ),
                      const SizedBox(width: 8),
                      ExpressiveMiniChip(
                        icon: Icons.close_rounded,
                        value: _mistakes.length,
                        foreground: x.practice,
                        background: x.practiceContainer,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Fixed prompt area at top - doesn't shift
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: QuizPromptCard(
                label: context.l10n.t('QUESTION {number}', {
                  'number': _index + 1,
                }),
                text: item.question,
                child: item.build && !_fullRun
                    ? Row(
                        spacing: 8,
                        children: [
                          IconButton.filledTonal(
                            onPressed: () => unawaited(
                              JapaneseTts.instance.speak(item.answer),
                            ),
                            tooltip: context.l10n.t('Read aloud'),
                            icon: const Icon(Icons.volume_up_rounded),
                          ),
                          SlowSpeakButton(item.answer, small: true),
                        ],
                      )
                    : null,
              ),
            ),
            // Scrollable options area
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 340),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0.08, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(
                  key: ValueKey(_index),
                  child: item.build
                      ? SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                          child: HangulBuilder(
                            word: item.answer,
                            checked: _checked,
                            onChanged: (word) =>
                                setState(() => _built = word),
                          ),
                        )
                      : _OptionsList(
                          item: item,
                          checked: _checked,
                          selected: _selected,
                          answerIndex: item.answerIndex,
                          onTap: _checked ? null : _select,
                          onSpeak: _speakOption,
                        ),
                ),
              ),
            ),
            // Fixed feedback area
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _checked ? _feedback(item) : const SizedBox.shrink(),
            ),
            // Fixed action button
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: FilledButton(
                onPressed: _checked
                    ? _next
                    : (_answer == null ? null : _check),
                style: expressivePrimaryButton(context),
                child: Text(
                  _checked
                      ? (isLast
                            ? context.l10n.t('See results')
                            : context.l10n.t('Next question'))
                      : context.l10n.t('Check answer'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------- summary

  Widget _summaryBody() {
    final scheme = _scheme;
    final x = _x;
    final total = _queue.length;
    final ratio = total == 0 ? 0.0 : _correct / total;
    final headline = ratio >= 0.9
        ? context.l10n.t('Excellent!')
        : ratio >= 0.6
        ? context.l10n.t('Nice work!')
        : context.l10n.t('Keep practicing!');

    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.elasticOut,
              builder: (context, value, child) =>
                  Transform.scale(scale: value, child: child),
              child: Icon(
                ratio >= 0.9
                    ? Icons.emoji_events_rounded
                    : ratio >= 0.6
                    ? Icons.check_circle_rounded
                    : Icons.thumb_up_rounded,
                size: 96,
                color: ratio >= 0.9
                    ? scheme.primary
                    : ratio >= 0.6
                    ? x.know
                    : x.practice,
              ),
            ),
            const SizedBox(height: 16),
            Text(headline, style: expressiveHeadline(context, size: 34)),
            if (_newBest) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: x.star.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  context.l10n.t('New best score'),
                  style: TextStyle(
                    color: x.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: ExpressiveStatTile(
                    icon: Icons.check_circle_rounded,
                    value: _correct,
                    label: context.l10n.t('Correct'),
                    background: x.knowContainer,
                    foreground: x.know,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ExpressiveStatTile(
                    icon: Icons.cancel_rounded,
                    value: _mistakes.length,
                    label: context.l10n.t('Wrong'),
                    background: x.practiceContainer,
                    foreground: x.practice,
                  ),
                ),
              ],
            ),
            if (_mistakes.isNotEmpty) ...[
              const SizedBox(height: 22),
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6, bottom: 10),
                  child: Text(
                    context.l10n.t('Review your mistakes:'),
                    style: TextStyle(
                      color: _scheme.onSurfaceVariant,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              ..._mistakes.map(
                (m) => Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 6,
                    horizontal: 6,
                  ),
                  child: Card(
                    child: ListTile(
                      leading: Icon(Icons.cancel_rounded, color: _scheme.error),
                      title: Text(m.item.question),
                      subtitle: Text(
                        '${context.l10n.t('Your answer')}: ${m.answer}\n'
                        '${context.l10n.t('Correct')}: ${m.item.options[m.item.answerIndex]}',
                      ),
                      isThreeLine: true,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                if (_fullRun) {
                  _loadSets();
                  setState(() => _phase = _Phase.detail);
                } else {
                  _startBuilding();
                }
              },
              style: expressivePrimaryButton(context),
              child: Text(
                _fullRun
                    ? context.l10n.t('Back to quiz')
                    : context.l10n.t('Next round'),
              ),
            ),
            const SizedBox(height: 10),
            if (_fullRun)
              OutlinedButton(
                onPressed: () => _startSession(),
                child: Text(context.l10n.t('Retry this quiz')),
              ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------- helpers

  Widget _emptyState() {
    final scheme = _scheme;
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.quiz_rounded, size: 54, color: scheme.primary),
            ),
            const SizedBox(height: 22),
            Text(
              context.l10n.t('No quizzes yet'),
              textAlign: TextAlign.center,
              style: expressiveHeadline(context, size: 28),
            ),
            const SizedBox(height: 10),
            Text(
              context.l10n.t(
                'Ask Tutor in the chat to create a quiz. It will show up here.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.primary.withValues(alpha: 0.8),
                fontSize: 16,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: widget.onBack,
              style: expressiveTonalButton(context, height: 52),
              child: Text(context.l10n.t('Back to chat')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard() => HangulBuildCard(
    title: context.l10n.t('Build words'),
    subtitle: context.l10n.t('Drag the letters to their place.'),
    onTap: () {
      Haptics.tap();
      unawaited(_startBuilding());
    },
  );

  // ---------------------------------------------------------------- tiles

  Widget _buildQuizTile({
    required Map<String, Object?> item,
    required double? best,
    required double? last,
    required int attempts,
    required int total,
    required VoidCallback onTap,
  }) {
    final scheme = _scheme;
    final x = _x;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: x.tile,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.quiz_rounded,
                  color: scheme.primary,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${item['title'] ?? context.l10n.t('Quiz')}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _x.ink,
                        fontSize: 16,
                        height: 1.3,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (best != null) ...[
                          Icon(
                            Icons.emoji_events_rounded,
                            size: 16,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${(best * 100).round()}%',
                            style: TextStyle(
                              color: scheme.primary,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Icon(
                          Icons.history_rounded,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$attempts ${context.l10n.t('Attempts')}',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------- feedback

  Widget _feedback(_QuizItem item) {
    final x = _x;
    final right = _isRight;
    final foreground = right ? x.know : x.practice;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: right ? x.knowContainer : x.practiceContainer,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                right ? Icons.check_circle_rounded : Icons.cancel_rounded,
                color: foreground,
                size: 26,
              ),
              const SizedBox(width: 10),
              Text(
                right
                    ? context.l10n.t('Correct!')
                    : context.l10n.t('Not quite'),
                style: TextStyle(
                  color: foreground,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          if (!right) ...[
            const SizedBox(height: 8),
            Text(
              context.l10n.t('Correct answer: {answer}', {
                'answer': item.options[item.answerIndex],
              }),
              style: TextStyle(
                color: x.ink,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (item.explanation.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              item.explanation,
              style: TextStyle(
                color: x.ink.withValues(alpha: 0.85),
                fontSize: 15,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Scrollable list of answer options.
class _OptionsList extends StatelessWidget {
  const _OptionsList({
    required this.item,
    required this.checked,
    required this.selected,
    required this.answerIndex,
    required this.onTap,
    required this.onSpeak,
  });

  final _QuizItem item;
  final bool checked;
  final int? selected;
  final int answerIndex;
  final ValueChanged<int>? onTap;
  final ValueChanged<String>? onSpeak;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        QuizOptions(
          children: [
            for (var i = 0; i < item.options.length; i++)
              QuizOptionTile(
                index: i,
                text: item.options[i],
                status: _getStatus(i, item, checked, selected, answerIndex),
                onTap: checked ? null : () => onTap?.call(i),
                onSpeak: () => onSpeak?.call(item.options[i]),
              ),
          ],
        ),
      ],
    );
  }

  QuizOptionStatus _getStatus(
    int i,
    _QuizItem item,
    bool checked,
    int? selected,
    int answerIndex,
  ) {
    if (!checked) {
      return selected == i ? QuizOptionStatus.selected : QuizOptionStatus.idle;
    }
    if (i == answerIndex) return QuizOptionStatus.correct;
    if (i == selected) return QuizOptionStatus.wrong;
    return QuizOptionStatus.dimmed;
  }
}
