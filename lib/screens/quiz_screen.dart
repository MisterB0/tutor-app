import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../data/local_learning_store.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../util/haptics.dart';
import '../util/japanese_tts.dart';
import '../widgets/expressive_components.dart';
import '../widgets/expressive_progress.dart';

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
  });

  final String question;
  final List<String> options;
  final int answerIndex;
  final String explanation;
}

class _Mistake {
  const _Mistake({required this.item, required this.answer});
  final _QuizItem item;
  final int answer;
}

enum _Phase { list, detail, session, summary }

enum _OptionStatus { idle, selected, correct, wrong, dimmed }

class _OptionColors {
  const _OptionColors({
    required this.background,
    required this.border,
    required this.badge,
    required this.badgeText,
    required this.text,
  });

  final Color background;
  final Color border;
  final Color badge;
  final Color badgeText;
  final Color text;
}

double _fontSizeFor(String text) {
  final length = text.runes.length;
  if (length <= 24) return 32;
  if (length <= 60) return 26;
  if (length <= 120) return 22;
  return 19;
}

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
  bool _checked = false;
  final List<_Mistake> _mistakes = [];
  double? _previousBest;
  bool _newBest = false;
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

  _QuizItem? _parseItem(Map<String, Object?> row) {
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
    );
  }

  Future<void> _openSet(Map<String, Object?> item) async {
    final id = item['id'] as String?;
    if (id == null) return;
    final rows = await widget.store.getQuizQuestions(id);
    if (!mounted) return;
    final parsed = rows.map(_parseItem).whereType<_QuizItem>().toList();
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

  void _check() {
    if (_selected == null) return;
    Haptics.tap();
    final item = _queue[_index];
    final isCorrect = _selected == item.answerIndex;
    setState(() {
      _checked = true;
      if (isCorrect) {
        _correct++;
      } else {
        _mistakes.add(_Mistake(item: item, answer: _selected!));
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
      _checked = false;
    });
  }

  Future<void> _finish() async {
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
        setState(() => _phase = _Phase.detail);
        _loadSets();
    }
  }

  // --------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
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
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(
                      begin: 0.96,
                      end: 1,
                    ).animate(animation),
                    child: child,
                  ),
                ),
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
    if (_sets.isEmpty) return _emptyState();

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

    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            context.l10n.t('Your quizzes'),
            style: expressiveHeadline(context, size: 32),
          ),
        ),
        const SizedBox(height: 12),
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
              context.l10n.t('Average best score: {score}%', {'score': (average * 100).round()}),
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
                    content: Text(context.l10n.t('This quiz and its results will be removed.')),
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

    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            '${item['title'] ?? context.l10n.t('Quiz')}',
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: expressiveHeadline(context, size: 28).copyWith(height: 1.1),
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
    );
  }

  // ------------------------------------------------------------- session

  Widget _sessionBody() {
    final scheme = _scheme;
    final x = _x;
    final item = _queue[_index];
    final isLast = _index + 1 >= _queue.length;
    final answered = _index + (_checked ? 1 : 0);

    return Column(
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
        _QuestionPrompt(
          item: item,
          index: _index,
          scheme: scheme,
          dark: Theme.of(context).brightness == Brightness.dark,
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
              child: _OptionsList(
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
            onPressed: _checked ? _next : (_selected == null ? null : _check),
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
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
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
              ..._mistakes.map((m) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                    child: Card(
                      child: ListTile(
                        leading: Icon(Icons.cancel_rounded, color: _scheme.error),
                        title: Text(m.item.question),
                        subtitle: Text(
                          '${context.l10n.t('Your answer')}: ${m.item.options[m.answer]}\n'
                          '${context.l10n.t('Correct')}: ${m.item.options[m.item.answerIndex]}',
                        ),
                        isThreeLine: true,
                      ),
                    ),
                  )),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                if (_fullRun) {
                  _loadSets();
                  setState(() => _phase = _Phase.detail);
                } else {
                  _startSession();
                }
              },
              style: expressivePrimaryButton(context),
              child: Text(_fullRun
                  ? context.l10n.t('Back to quiz')
                  : context.l10n.t('Try again')),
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
    );
  }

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
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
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
                child: Icon(Icons.quiz_rounded, color: scheme.primary, size: 28),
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
                          Icon(Icons.emoji_events_rounded, size: 16, color: scheme.primary),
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
                        Icon(Icons.history_rounded, size: 16, color: scheme.onSurfaceVariant),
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
    final right = _selected == item.answerIndex;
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

/// Fixed prompt widget at the top of the quiz session.
class _QuestionPrompt extends StatelessWidget {
  const _QuestionPrompt({
    required this.item,
    required this.index,
    required this.scheme,
    required this.dark,
  });

  final _QuizItem item;
  final int index;
  final ColorScheme scheme;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        decoration: BoxDecoration(
          color: scheme.primary,
          borderRadius: BorderRadius.circular(32),
          boxShadow: [
            BoxShadow(
              color: (dark ? Colors.black : scheme.primary).withValues(
                alpha: dark ? 0.35 : 0.22,
              ),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: scheme.onPrimary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                context.l10n.t('QUESTION {number}', {'number': index + 1}),
                style: TextStyle(
                  color: scheme.onPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              item.question,
              style: TextStyle(
                color: scheme.onPrimary,
                fontSize: _fontSizeFor(item.question),
                height: 1.3,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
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
    final scheme = Theme.of(context).colorScheme;
    final x = ExpressiveColors.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        for (var i = 0; i < item.options.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _OptionTile(
              index: i,
              text: item.options[i],
              status: _getStatus(i, item, checked, selected, answerIndex),
              colors: _getOptionColors(
                _getStatus(i, item, checked, selected, answerIndex),
                scheme,
                x,
              ),
              onTap: checked ? null : () => onTap?.call(i),
              onSpeak: () => onSpeak?.call(item.options[i]),
            ),
          ),
      ],
    );
  }

  _OptionStatus _getStatus(int i, _QuizItem item, bool checked, int? selected, int answerIndex) {
    if (!checked) {
      return selected == i ? _OptionStatus.selected : _OptionStatus.idle;
    }
    if (i == answerIndex) return _OptionStatus.correct;
    if (i == selected) return _OptionStatus.wrong;
    return _OptionStatus.dimmed;
  }

  _OptionColors _getOptionColors(_OptionStatus status, ColorScheme scheme, ExpressiveColors x) {
    switch (status) {
      case _OptionStatus.idle:
        return _OptionColors(
          background: x.tile,
          border: Colors.transparent,
          badge: scheme.primary.withValues(alpha: 0.14),
          badgeText: scheme.primary,
          text: x.ink,
        );
      case _OptionStatus.selected:
        return _OptionColors(
          background: x.tileAlt,
          border: scheme.primary,
          badge: scheme.primary,
          badgeText: scheme.onPrimary,
          text: x.ink,
        );
      case _OptionStatus.correct:
        return _OptionColors(
          background: x.knowContainer,
          border: x.know,
          badge: x.know,
          badgeText: x.onKnow,
          text: x.ink,
        );
      case _OptionStatus.wrong:
        return _OptionColors(
          background: x.practiceContainer,
          border: x.practice,
          badge: x.practice,
          badgeText: x.onPractice,
          text: x.ink,
        );
      case _OptionStatus.dimmed:
        return _OptionColors(
          background: x.tile.withValues(alpha: 0.55),
          border: Colors.transparent,
          badge: scheme.primary.withValues(alpha: 0.08),
          badgeText: scheme.primary.withValues(alpha: 0.5),
          text: x.ink.withValues(alpha: 0.55),
        );
    }
  }
}

/// Option tile with TTS support for Japanese text.
class _OptionTile extends StatefulWidget {
  const _OptionTile({
    required this.index,
    required this.text,
    required this.status,
    required this.colors,
    required this.onTap,
    this.onSpeak,
  });

  final int index;
  final String text;
  final _OptionStatus status;
  final _OptionColors colors;
  final VoidCallback? onTap;
  final VoidCallback? onSpeak;

  @override
  State<_OptionTile> createState() => _OptionTileState();
}

class _OptionTileState extends State<_OptionTile> {
  bool _pressed = false;

  static const BorderRadius _evenRadius = BorderRadius.only(
    topLeft: Radius.circular(30),
    topRight: Radius.circular(16),
    bottomLeft: Radius.circular(16),
    bottomRight: Radius.circular(30),
  );
  static const BorderRadius _oddRadius = BorderRadius.only(
    topLeft: Radius.circular(16),
    topRight: Radius.circular(30),
    bottomLeft: Radius.circular(30),
    bottomRight: Radius.circular(16),
  );

  @override
  Widget build(BuildContext context) {
    final status = widget.status;
    final colors = widget.colors;
    final radius = _pressed && widget.onTap != null
        ? BorderRadius.circular(18)
        : (widget.index.isEven ? _evenRadius : _oddRadius);
    final letter = String.fromCharCode(65 + widget.index);

    final Widget badgeChild;
    if (status == _OptionStatus.correct) {
      badgeChild = Icon(Icons.check_rounded, size: 22, color: colors.badgeText);
    } else if (status == _OptionStatus.wrong) {
      badgeChild = Icon(Icons.close_rounded, size: 22, color: colors.badgeText);
    } else {
      badgeChild = Text(
        letter,
        style: TextStyle(
          color: colors.badgeText,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      );
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(
        begin: 0,
        end: status == _OptionStatus.wrong ? 1 : 0,
      ),
      duration: const Duration(milliseconds: 450),
      builder: (context, value, child) => Transform.translate(
        offset: Offset(math.sin(value * math.pi * 6) * 9 * (1 - value), 0),
        child: child,
      ),
      child: AnimatedScale(
        scale: status == _OptionStatus.correct ? 1.02 : 1,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutBack,
        child: Semantics(
          button: widget.onTap != null,
          selected: status == _OptionStatus.selected,
          label: context.l10n.t('Option {letter}: {text}', {
            'letter': letter,
            'text': widget.text,
          }),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: widget.onTap == null
                ? null
                : (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            onTap: () {
              if (widget.onTap != null) {
                widget.onTap!();
                if (widget.onSpeak != null) {
                  widget.onSpeak!();
                }
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              padding: const EdgeInsets.fromLTRB(12, 12, 18, 12),
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: radius,
                border: Border.all(color: colors.border, width: 2),
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 260),
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.badge,
                      shape: BoxShape.circle,
                    ),
                    child: badgeChild,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      widget.text,
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 17,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}