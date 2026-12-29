import 'dart:async';
import 'dart:math' as math;
import '../study/progress.dart';
import '../study/learning_language.dart';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../data/local_learning_store.dart';
import '../l10n/app_localizations.dart';
import '../study/spaced_repetition.dart';
import '../theme/app_theme.dart';
import '../util/japanese_tts.dart';
import '../widgets/japanese_text.dart';
import '../widgets/quiz_widgets.dart';
import '../widgets/text_fields_dialog.dart';
import '../widgets/bouncy_row.dart';
import '../widgets/edge_bleed.dart';
import '../widgets/expressive_components.dart';
import '../widgets/expressive_progress.dart';

/// Flashcard study experience in the style of Material 3 Expressive: big
/// rounded and morphing shapes, spring motion, bold type and tonal colour.
/// All colours come from the active theme, so it follows the selected theme
/// and the device's light/dark setting.
///
/// Flow: set list -> set detail (progress) -> study session -> summary.
class FlashcardsScreen extends StatefulWidget {
  const FlashcardsScreen({
    required this.store,
    required this.onBack,
    this.initialSetId,
    super.key,
  });

  final LocalLearningStore store;
  final VoidCallback onBack;
  final String? initialSetId;

  @override
  State<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

enum _Phase { list, detail, session, summary }

class _Rating {
  _Rating(this.cardId, this.previousKnown, this.known, this.snapshot);

  final String cardId;
  final bool previousKnown;
  final bool known;

  /// The card row before the rating, so undo can restore its exact schedule.
  final Map<String, Object?> snapshot;

  /// Takes the stored rating back. Set once it is written.
  Future<void> Function()? takeBack;
}

class _FlashcardsScreenState extends State<FlashcardsScreen>
    with TickerProviderStateMixin {
  static const SpringDescription _spring = SpringDescription(
    mass: 1,
    stiffness: 300,
    damping: 24,
  );

  List<Map<String, Object?>> _sets = [];
  bool _loading = true;
  _Phase _phase = _Phase.list;

  Map<String, Object?>? _set;
  List<Map<String, Object?>> _cards = [];
  final Map<String, bool> _knownById = {};

  List<Map<String, Object?>> _queue = [];
  int _index = 0;
  int _known = 0;
  int _missed = 0;
  final List<String> _missedIds = [];
  final List<_Rating> _history = [];

  /// Ratings and undos reach the database one after the other, however fast the
  /// learner is.
  Future<void> _writes = Future<void>.value();

  Future<void> _queueWrite(Future<void> Function() write) =>
      _writes = _writes.then((_) => write()).catchError((Object error) {
        debugPrint('Could not store a card rating: $error');
      });
  bool _shuffle = true;
  bool _flipped = false;
  bool _busy = false;
  double _cardWidth = 360;

  /// True while the queue comes from the spaced-repetition schedule instead of
  /// a hand-picked set. Review sessions use the four rating buttons.
  bool _reviewMode = false;

  /// New or overdue cards across all sets, for the list header badge.
  int _dueTotal = 0;

  late final AnimationController _flip = AnimationController.unbounded(
    vsync: this,
  );
  late final AnimationController _drag = AnimationController.unbounded(
    vsync: this,
  );
  late final AnimationController _enter = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );

  ColorScheme get _scheme => Theme.of(context).colorScheme;
  ExpressiveColors get _x => ExpressiveColors.of(context);

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _flip.dispose();
    _drag.dispose();
    _enter.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- data

  static int _count(Object? value) => (value as num?)?.toInt() ?? 0;

  Future<void> _init() async {
    await _loadSets();
    final id = widget.initialSetId;
    if (id == null || !mounted) return;
    final match = _sets.where((item) => item['id'] == id).firstOrNull;
    if (match != null) await _openSet(match);
  }

  Future<void> _loadSets() async {
    try {
      final sets = await widget.store.getFlashcardSets();
      if (!mounted) return;
      setState(() {
        _sets = sets;
        _dueTotal = sets.fold<int>(
          0,
          (sum, item) => sum + _count(item['due_count']),
        );
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openSet(Map<String, Object?> item) async {
    final id = item['id'] as String?;
    if (id == null) return;
    final cards = await widget.store.getFlashcards(id);
    if (!mounted) return;
    HapticFeedback.selectionClick();
    setState(() {
      _set = item;
      _cards = cards;
      _knownById
        ..clear()
        ..addEntries(
          cards.map(
            (c) => MapEntry(c['id'] as String, _count(c['known']) == 1),
          ),
        );
      _phase = _Phase.detail;
    });
  }

  Future<void> _resetProgress(Map<String, Object?> item) async {
    final id = item['id'] as String?;
    if (id == null) return;
    await widget.store.resetFlashcardProgress(id);
    if (_set?['id'] == id) {
      for (final key in _knownById.keys.toList()) {
        _knownById[key] = false;
      }
    }
    await _loadSets();
  }

  Future<void> _confirmDelete(Map<String, Object?> item) async {
    final id = item['id'] as String?;
    if (id == null) return;
    final x = _x;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: x.tile,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
        title: Text(
          context.l10n.t('Delete this set?'),
          style: TextStyle(color: x.ink, fontWeight: FontWeight.w800),
        ),
        content: Text(
          context.l10n.t('“{title}” and its progress will be removed.', {
            'title': item['title'],
          }),
          style: TextStyle(color: x.ink),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.t('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: x.practice,
              foregroundColor: x.onPractice,
            ),
            child: Text(context.l10n.t('Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.store.deleteFlashcardSet(id);
    await _loadSets();
  }

  // ------------------------------------------------------------- own cards

  Future<void> _newSet() async {
    final values = await showTextFieldsDialog(
      context,
      title: context.l10n.t('New set'),
      labels: [context.l10n.t('Set name')],
    );
    if (values == null) return;
    final id = await widget.store.createFlashcardDeck(title: values.first);
    await _loadSets();
    final set = _sets.where((item) => item['id'] == id).firstOrNull;
    if (set != null && mounted) await _openSet(set);
  }

  /// Adds a card to the open set, or changes [card].
  Future<void> _editCard([Map<String, Object?>? card]) async {
    final set = _set;
    if (set == null) return;
    final l10n = context.l10n;
    final values = await showTextFieldsDialog(
      context,
      title: l10n.t(card == null ? 'Add card' : 'Edit card'),
      labels: [l10n.t('Front side'), l10n.t('Back side')],
      initial: [
        if (card != null) ...['${card['front']}', '${card['back']}'],
      ],
    );
    if (values == null) return;
    final [front, back] = values;
    if (card == null) {
      final added = await widget.store.addFlashcardToSet(
        setId: '${set['id']}',
        front: front,
        back: back,
      );
      if (!added && mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(l10n.t('This card is already in the set.'))),
        );
      }
    } else {
      await widget.store.updateFlashcard(
        '${card['id']}',
        front: front,
        back: back,
      );
    }
    await _openSet(set);
    await _loadSets();
  }

  Future<void> _deleteCard(Map<String, Object?> card) async {
    final set = _set;
    if (set == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.t('Delete card')),
        content: Text('${card['front']}  ·  ${card['back']}'),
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
    if (confirmed != true) return;
    await widget.store.deleteFlashcard('${card['id']}');
    await _openSet(set);
    await _loadSets();
  }

  Widget _cardRow(Map<String, Object?> card) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: _x.tile,
      borderRadius: BorderRadius.circular(20),
      child: ListTile(
        onTap: () => _editCard(card),
        contentPadding: const EdgeInsets.only(left: 16, right: 4),
        title: Text(
          '${card['front']}',
          style: TextStyle(color: _x.ink, fontWeight: FontWeight.w800),
        ),
        subtitle: Text('${card['back']}', style: TextStyle(color: _x.ink)),
        trailing: IconButton(
          onPressed: () => _deleteCard(card),
          tooltip: context.l10n.t('Delete card'),
          icon: const Icon(Icons.delete_outline_rounded),
        ),
      ),
    ),
  );

  // ------------------------------------------------------------- session

  void _resetMotion() {
    _flip.value = 0;
    _drag.value = 0;
  }

  void _playEntrance() {
    _enter.value = 0;
    _enter.animateWith(SpringSimulation(_spring, 0, 1, 0));
  }

  void _startSession({bool onlyUnknown = false, List<String>? ids}) {
    final queue = _cards.where((card) {
      final id = card['id'] as String;
      if (ids != null) return ids.contains(id);
      if (onlyUnknown) return !(_knownById[id] ?? false);
      return true;
    }).toList();
    if (queue.isEmpty) return;
    if (_shuffle) queue.shuffle(math.Random());
    _resetMotion();
    _busy = false;
    HapticFeedback.mediumImpact();
    setState(() {
      _queue = queue;
      _index = 0;
      _known = 0;
      _missed = 0;
      _missedIds.clear();
      _history.clear();
      _flipped = false;
      _reviewMode = false;
      _phase = _Phase.session;
    });
    _playEntrance();
  }

  static bool _isDue(Map<String, Object?> card, DateTime now) {
    final due = (card['due_at'] as num?)?.toInt();
    return due == null || due <= now.millisecondsSinceEpoch;
  }

  /// Starts a spaced-repetition session with every new or overdue card, either
  /// across all sets or only the open one.
  Future<void> _startReview({String? setId}) async {
    final cards = await widget.store.getDueFlashcards(setId: setId);
    if (!mounted) return;
    if (cards.isEmpty) {
      setState(() => _dueTotal = 0);
      await _loadSets();
      return;
    }
    final now = DateTime.now();
    final queue = cards.where((card) => _isDue(card, now)).toList();
    if (queue.isEmpty) return;
    if (_shuffle) queue.shuffle(math.Random());
    _resetMotion();
    _busy = false;
    HapticFeedback.mediumImpact();
    setState(() {
      _queue = queue;
      _index = 0;
      _known = 0;
      _missed = 0;
      _missedIds.clear();
      _history.clear();
      _flipped = false;
      _reviewMode = true;
      _phase = _Phase.session;
    });
    _playEntrance();
  }

  Future<void> _reloadCurrentSet() async {
    final id = _set?['id'] as String?;
    if (id == null) return;
    final cards = await widget.store.getFlashcards(id);
    if (!mounted) return;
    setState(() {
      _cards = cards;
      _knownById
        ..clear()
        ..addEntries(
          cards.map(
            (c) => MapEntry(c['id'] as String, _count(c['known']) == 1),
          ),
        );
    });
  }

  void _toggleFlip() {
    if (_busy) return;
    HapticFeedback.selectionClick();
    setState(() => _flipped = !_flipped);
    // Turning the card reads its Japanese side, so the word is heard.
    if (_flipped) {
      final card = _queue[_index];
      final back = '${card['back']}';
      _speak(
        LearningLanguage.current.isJapanese &&
                JapaneseTts.containsJapanese(back)
            ? back
            : '${card['front']}',
      );
    }
    _flip.animateWith(
      SpringSimulation(_spring, _flip.value, _flipped ? 1 : 0, _flip.velocity),
    );
  }

  static final RegExp _japaneseRuns = RegExp(
    r'[\u3040-\u30ff\u3400-\u9fff々][\u3000-\u30ff\u3400-\u9fff々！？]*',
  );

  /// Reads only the Japanese parts; the meaning is not for a Japanese voice.
  void _speak(String text) {
    // A Japanese voice gets only the Japanese parts of a card.
    final spoken = LearningLanguage.current.isJapanese
        ? _japaneseRuns.allMatches(text).map((m) => m[0]).join('、')
        : text;
    if (JapaneseTts.speakable(spoken)) {
      unawaited(JapaneseTts.instance.speak(spoken));
    }
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_busy) return;
    _drag.value += details.delta.dx;
  }

  void _onDragEnd(DragEndDetails details) {
    if (_busy) return;
    final dx = _drag.value;
    final velocity = details.primaryVelocity ?? 0;
    final farEnough = dx.abs() > _cardWidth * 0.28;
    final fastEnough = velocity.abs() > 900 && dx.abs() > 24;
    if (farEnough || fastEnough) {
      _flingOut(dx.abs() > 24 ? dx > 0 : velocity > 0);
    } else {
      _drag.animateWith(SpringSimulation(_spring, dx, 0, velocity));
    }
  }

  Future<void> _flingOut(bool known) async {
    if (_busy) return;
    _busy = true;
    HapticFeedback.lightImpact();
    await _drag.animateTo(
      (known ? 1 : -1) * _cardWidth * 1.4,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeIn,
    );
    if (!mounted) return;
    await _commitRating(known ? ReviewRating.good : ReviewRating.again);
    _busy = false;
  }

  Future<void> _commitRating(ReviewRating rating) async {
    final card = _queue[_index];
    final id = card['id'] as String;
    final previous = _knownById[id] ?? false;
    final correct = rating != ReviewRating.again;
    final entry = _Rating(id, previous, correct, Map.of(card));
    _history.add(entry);
    _knownById[id] = correct;
    final finished = _index + 1 >= _queue.length;
    _resetMotion();
    setState(() {
      if (correct) {
        _known++;
      } else {
        _missed++;
        _missedIds.add(id);
      }
      _index++;
      _flipped = false;
      if (finished) _phase = _Phase.summary;
    });
    if (!finished) _playEntrance();
    final write = _queueWrite(() async {
      entry.takeBack = await widget.store.reviewFlashcardWithUndo(
        id,
        rating,
        xp: Xp.card,
      );
    });
    unawaited(widget.store.recordLearningActivity());
    if (finished) {
      // Wait for the write so the refreshed due count cannot race the summary.
      await write;
      if (!mounted) return;
      await _loadSets();
      await _reloadCurrentSet();
    } else {
      unawaited(write);
    }
  }

  void _undo() {
    if (_busy || _history.isEmpty) return;
    final last = _history.removeLast();
    _knownById[last.cardId] = last.previousKnown;
    unawaited(_queueWrite(() async => last.takeBack?.call()));
    final queued = _queue.indexWhere((card) => card['id'] == last.cardId);
    if (queued >= 0) _queue[queued] = Map.of(last.snapshot);
    _resetMotion();
    HapticFeedback.selectionClick();
    setState(() {
      if (last.known) {
        _known--;
      } else {
        _missed--;
        _missedIds.remove(last.cardId);
      }
      _index = math.max(0, _index - 1);
      _flipped = false;
      _phase = _Phase.session;
    });
    _playEntrance();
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
        _resetMotion();
        _busy = false;
        if (_reviewMode && _set == null) {
          setState(() => _phase = _Phase.list);
          _loadSets();
        } else {
          setState(() => _phase = _Phase.detail);
          _loadSets();
        }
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
            _topBar(),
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

  Widget _topBar() {
    final isList = _phase == _Phase.list;
    return Row(
      children: [
        ExpressiveRoundButton(
          icon: isList ? Icons.close_rounded : Icons.arrow_back_rounded,
          tooltip: isList ? context.l10n.t('Close') : context.l10n.t('Back'),
          onPressed: _back,
        ),
        const Spacer(),
        if (_phase == _Phase.session)
          ExpressiveRoundButton(
            icon: Icons.undo_rounded,
            tooltip: context.l10n.t('Undo last card'),
            onPressed: _history.isEmpty ? null : _undo,
          ),
      ],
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

    var total = 0;
    var known = 0;
    for (final item in _sets) {
      total += _count(item['card_count']);
      known += _count(item['known_count']);
    }
    final ratio = total == 0 ? 0.0 : known / total;

    return EdgeBleed(
      gap: 12,
      builder: (context, bottom) => ListView(
        padding: EdgeInsets.only(top: 4, bottom: 16 + bottom),
        children: [
          if (_dueTotal > 0) StaggeredEntrance(index: 0, child: _reviewHero()),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.t('Flashcards'),
                  style: expressiveHeadline(context),
                ),
                const SizedBox(height: 6),
                Text(
                  '${context.l10n.count('{count} set', '{count} sets', _sets.length)} · ${context.l10n.count('{count} card', '{count} cards', total)}',
                  style: TextStyle(
                    color: scheme.primary.withValues(alpha: 0.8),
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: WavyProgressIndicator(
                        value: ratio,
                        color: scheme.primary,
                        trackColor: scheme.primary.withValues(alpha: 0.18),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${(ratio * 100).round()}%',
                      style: TextStyle(
                        color: scheme.primary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  context.l10n.t('mastered overall'),
                  style: TextStyle(
                    color: scheme.primary.withValues(alpha: 0.7),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: FilledButton.icon(
              onPressed: _newSet,
              icon: const Icon(Icons.add_rounded),
              label: Text(context.l10n.t('New set')),
              style: expressiveTonalButton(context, height: 52),
            ),
          ),
          for (var i = 0; i < _sets.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: StaggeredEntrance(
                key: ValueKey('set_${_sets[i]['id']}'),
                index: i + 1,
                child: _setTile(_sets[i], i),
              ),
            ),
        ],
      ),
    );
  }

  Widget _reviewHero() {
    final scheme = _scheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ExpressiveTile(
        color: scheme.primary,
        radius: const BorderRadius.only(
          topLeft: Radius.circular(38),
          topRight: Radius.circular(20),
          bottomLeft: Radius.circular(20),
          bottomRight: Radius.circular(38),
        ),
        padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
        onTap: () => _startReview(),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: scheme.onPrimary.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(
                Icons.bolt_rounded,
                color: scheme.onPrimary,
                size: 30,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.t('Ready to review'),
                    style: TextStyle(
                      color: scheme.onPrimary,
                      fontSize: 20,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.t(
                      _dueTotal == 1
                          ? '{count} card is due today'
                          : '{count} cards are due today',
                      {'count': _dueTotal},
                    ),
                    style: TextStyle(
                      color: scheme.onPrimary.withValues(alpha: 0.82),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_rounded,
              color: scheme.onPrimary,
              size: 26,
            ),
          ],
        ),
      ),
    );
  }

  Widget _setTile(Map<String, Object?> item, int index) {
    final scheme = _scheme;
    final x = _x;
    final count = _count(item['card_count']);
    final known = _count(item['known_count']);
    final due = _count(item['due_count']);
    final toPractice = count - known;
    final ratio = count == 0 ? 0.0 : known / count;
    final even = index.isEven;
    final radius = even
        ? const BorderRadius.only(
            topLeft: Radius.circular(38),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(38),
          )
        : const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(38),
            bottomLeft: Radius.circular(38),
            bottomRight: Radius.circular(18),
          );
    final cardsLabel = context.l10n.count(
      '{count} card',
      '{count} cards',
      count,
    );
    final subtitle = count == 0
        ? context.l10n.t('Empty set')
        : due > 0
        ? context.l10n.t('{cards} · {count} due', {
            'cards': cardsLabel,
            'count': due,
          })
        : toPractice == 0
        ? context.l10n.t('{cards} · mastered', {'cards': cardsLabel})
        : context.l10n.t('{cards} · {count} to practice', {
            'cards': cardsLabel,
            'count': toPractice,
          });

    return ExpressiveTile(
      color: even ? x.tile : x.tileAlt,
      radius: radius,
      onTap: () => _openSet(item),
      child: Row(
        children: [
          ProgressRing(
            value: ratio,
            size: 62,
            strokeWidth: 8,
            color: scheme.primary,
            trackColor: scheme.primary.withValues(alpha: 0.16),
            child: Text(
              '${(ratio * 100).round()}%',
              style: TextStyle(
                color: scheme.primary,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item['title'] ?? context.l10n.t('Flashcards')}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: x.ink,
                    fontSize: 19,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: x.ink.withValues(alpha: 0.7),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (due > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                '$due',
                style: TextStyle(
                  color: scheme.onPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          PopupMenuButton<String>(
            tooltip: context.l10n.t('More'),
            icon: Icon(Icons.more_vert_rounded, color: x.ink),
            color: x.tile,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            onSelected: (value) {
              if (value == 'reset') _resetProgress(item);
              if (value == 'delete') _confirmDelete(item);
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'reset',
                child: Text(
                  context.l10n.t('Reset progress'),
                  style: TextStyle(color: x.ink),
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Text(
                  context.l10n.t('Delete set'),
                  style: TextStyle(color: x.ink),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    final scheme = _scheme;
    final x = _x;
    return Center(
      // Scrolls where the screen is too short, as on a phone held sideways.
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: x.tileAlt,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(52),
                  topRight: Radius.circular(24),
                  bottomLeft: Radius.circular(24),
                  bottomRight: Radius.circular(52),
                ),
              ),
              child: Icon(Icons.style_rounded, size: 54, color: scheme.primary),
            ),
            const SizedBox(height: 22),
            Text(
              context.l10n.t('No flashcards yet'),
              textAlign: TextAlign.center,
              style: expressiveHeadline(context, size: 28),
            ),
            const SizedBox(height: 10),
            Text(
              context.l10n.t(
                LearningLanguage.current.isJapanese
                    ? 'Ask Tutor in the chat to create a flashcard set, or add words from the Dictionary. They will show up here.'
                    : 'Ask Tutor in the chat to create a flashcard set. It will show up here.',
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
            FilledButton.icon(
              onPressed: _newSet,
              icon: const Icon(Icons.add_rounded),
              label: Text(context.l10n.t('New set')),
              style: expressivePrimaryButton(context),
            ),
            const SizedBox(height: 10),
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

  // -------------------------------------------------------------- detail

  Widget _detailBody() {
    final item = _set;
    if (item == null) return const SizedBox.shrink();
    final scheme = _scheme;
    final x = _x;
    final total = _cards.length;
    final known = _cards.where((c) => _knownById[c['id']] ?? false).length;
    final toPractice = total - known;
    final ratio = total == 0 ? 0.0 : known / total;
    final now = DateTime.now();
    final due = _cards.where((card) => _isDue(card, now)).length;

    return EdgeBleed(
      gap: 12,
      builder: (context, bottom) => ListView(
        padding: EdgeInsets.only(top: 4, bottom: 16 + bottom),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '${item['title'] ?? context.l10n.t('Flashcards')}',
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
              value: ratio,
              size: 190,
              strokeWidth: 20,
              color: scheme.primary,
              trackColor: scheme.primary.withValues(alpha: 0.15),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${(ratio * 100).round()}%',
                    style: TextStyle(
                      color: scheme.primary,
                      fontSize: 46,
                      height: 1,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.t('mastered'),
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
                  icon: Icons.check_circle_rounded,
                  value: known,
                  label: context.l10n.t('Known'),
                  background: x.knowContainer,
                  foreground: x.know,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ExpressiveStatTile(
                  icon: Icons.replay_circle_filled_rounded,
                  value: toPractice,
                  label: context.l10n.t('To practice'),
                  background: x.practiceContainer,
                  foreground: x.practice,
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
                color: _shuffle ? scheme.onPrimary : scheme.primary,
              ),
              label: Text(context.l10n.t('Shuffle cards')),
              selected: _shuffle,
              showCheckmark: false,
              onSelected: (value) => setState(() => _shuffle = value),
              shape: const StadiumBorder(),
              side: BorderSide.none,
              backgroundColor: x.tile,
              selectedColor: scheme.primary,
              labelStyle: TextStyle(
                color: _shuffle ? scheme.onPrimary : scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 18),
          if (total == 0)
            Text(
              context.l10n.t('This set has no cards yet.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.primary.withValues(alpha: 0.8),
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            )
          else ...[
            if (due > 0) ...[
              FilledButton.icon(
                onPressed: () => _startReview(setId: '${item['id']}'),
                icon: const Icon(Icons.bolt_rounded, size: 28),
                label: Text(
                  context.l10n.t('Review {cards} due', {
                    'cards': context.l10n.count(
                      '{count} card',
                      '{count} cards',
                      due,
                    ),
                  }),
                ),
                style: expressivePrimaryButton(context),
              ),
              const SizedBox(height: 10),
            ],
            FilledButton.icon(
              onPressed: () => toPractice > 0
                  ? _startSession(onlyUnknown: true)
                  : _startSession(),
              icon: Icon(
                toPractice > 0
                    ? Icons.play_arrow_rounded
                    : Icons.replay_rounded,
                size: 28,
              ),
              label: Text(
                toPractice > 0
                    ? context.l10n.t('Practice {cards}', {
                        'cards': context.l10n.count(
                          '{count} card',
                          '{count} cards',
                          toPractice,
                        ),
                      })
                    : context.l10n.t('Study all again'),
              ),
              style: due > 0
                  ? expressiveTonalButton(context, height: 56)
                  : expressivePrimaryButton(context),
            ),
            if (toPractice > 0 && known > 0) ...[
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => _startSession(),
                icon: const Icon(Icons.style_rounded),
                label: Text(
                  context.l10n.t('Study all {cards}', {
                    'cards': context.l10n.count(
                      '{count} card',
                      '{count} cards',
                      total,
                    ),
                  }),
                ),
                style: expressiveTonalButton(context, height: 56),
              ),
            ],
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () => _editCard(),
            icon: const Icon(Icons.add_rounded),
            label: Text(context.l10n.t('Add card')),
            style: expressiveTonalButton(context, height: 52),
          ),
          const SizedBox(height: 12),
          for (final card in _cards) _cardRow(card),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- session

  Widget _sessionBody() {
    final scheme = _scheme;
    final x = _x;
    final card = _queue[_index];
    final front = '${card['front']}';
    final back = '${card['back']}';
    final remaining = _queue.length - _index - 1;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: WavyProgressIndicator(
                value: _index / _queue.length,
                color: scheme.primary,
                trackColor: scheme.primary.withValues(alpha: 0.18),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${math.min(_index + 1, _queue.length)} / ${_queue.length}',
              style: TextStyle(
                color: scheme.primary,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            ExpressiveMiniChip(
              icon: Icons.check_rounded,
              value: _known,
              foreground: x.know,
              background: x.knowContainer,
            ),
            const SizedBox(width: 8),
            ExpressiveMiniChip(
              icon: Icons.replay_rounded,
              value: _missed,
              foreground: x.practice,
              background: x.practiceContainer,
            ),
            const Spacer(),
            Text(
              context.l10n.t('{count} left', {'count': _queue.length - _index}),
              style: TextStyle(
                color: scheme.primary.withValues(alpha: 0.75),
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              _cardWidth = constraints.maxWidth;
              return Padding(
                padding: const EdgeInsets.only(bottom: 30),
                child: Stack(
                  children: [
                    if (remaining > 1)
                      _backdrop(scale: 0.88, dy: 30, color: x.tileAlt),
                    if (remaining > 0)
                      _backdrop(
                        scale: 0.94,
                        dy: 15,
                        color: x.cardBack.withValues(alpha: 0.85),
                      ),
                    Positioned.fill(child: _draggableCard(front, back)),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 4),
        _sessionActions(),
        const SizedBox(height: 10),
        Text(
          _reviewMode
              ? context.l10n.t('Tap to flip · rate how well you knew it')
              : context.l10n.t('Tap to flip · swipe right if you know it'),
          style: TextStyle(
            color: scheme.primary.withValues(alpha: 0.7),
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _sessionActions() {
    final x = _x;
    if (!_reviewMode) {
      return BouncyRow(
        gap: 4,
        children: [
          ConnectedGroupButton(
            label: context.l10n.t('Practice'),
            icon: Icons.replay_rounded,
            background: x.practiceContainer,
            foreground: x.practice,
            leading: true,
            onTap: () => _flingOut(false),
          ),
          ConnectedGroupButton(
            label: context.l10n.t('Know it'),
            icon: Icons.check_rounded,
            background: x.know,
            foreground: x.onKnow,
            leading: false,
            onTap: () => _flingOut(true),
          ),
        ],
      );
    }
    if (!_flipped) {
      return FilledButton.icon(
        onPressed: _toggleFlip,
        icon: const Icon(Icons.visibility_rounded, size: 26),
        label: Text(context.l10n.t('Show answer')),
        style: expressivePrimaryButton(context, height: 60),
      );
    }
    return BouncyRow(
      gap: 6,
      children: [
        for (final rating in ReviewRating.values) _ratingButton(rating),
      ],
    );
  }

  Widget _ratingButton(ReviewRating rating) {
    final scheme = _scheme;
    final x = _x;
    final (background, foreground) = switch (rating) {
      ReviewRating.again => (x.practiceContainer, x.practice),
      ReviewRating.hard => (x.tileAlt, x.ink),
      ReviewRating.good => (x.knowContainer, x.know),
      ReviewRating.easy => (scheme.primary, scheme.onPrimary),
    };
    final card = _queue[_index];
    final now = DateTime.now();
    final schedule = scheduleReview(
      rating: rating,
      reps: (card['reps'] as num?)?.toInt() ?? 0,
      intervalDays: (card['interval_days'] as num?)?.toDouble() ?? 0,
      ease: (card['ease'] as num?)?.toDouble() ?? 2.5,
      lapses: (card['lapses'] as num?)?.toInt() ?? 0,
      now: now,
    );
    final hint = formatReviewInterval(
      schedule.dueAt.difference(now),
      context.l10n,
    );
    final ratingLabel = context.l10n.t(rating.label);

    return Semantics(
      button: true,
      label: context.l10n.t('{label}, next review in {hint}', {
        'label': ratingLabel,
        'hint': hint,
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_busy) return;
          HapticFeedback.lightImpact();
          _commitRating(rating);
        },
        child: Container(
          height: 62,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                ratingLabel,
                style: TextStyle(
                  color: foreground,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                hint,
                style: TextStyle(
                  color: foreground.withValues(alpha: 0.75),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _backdrop({
    required double scale,
    required double dy,
    required Color color,
  }) {
    return Positioned.fill(
      child: Transform.translate(
        offset: Offset(0, dy),
        child: Transform.scale(
          scale: scale,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(40),
            ),
          ),
        ),
      ),
    );
  }

  Widget _draggableCard(String front, String back) {
    return AnimatedBuilder(
      animation: Listenable.merge([_drag, _enter]),
      builder: (context, _) {
        final dx = _drag.value;
        final tilt = (dx / _cardWidth) * 0.3;
        final scale = 0.88 + 0.12 * _enter.value;
        return Opacity(
          opacity: _enter.value.clamp(0.0, 1.0).toDouble(),
          child: Transform.translate(
            offset: Offset(dx, 0),
            child: Transform.rotate(
              angle: tilt,
              child: Transform.scale(
                scale: scale,
                child: Semantics(
                  button: true,
                  label: _flipped
                      ? context.l10n.t(
                          'Answer: {answer}. Double tap to show the question.',
                          {'answer': back},
                        )
                      : context.l10n.t(
                          'Question: {question}. Double tap to show the answer.',
                          {'question': front},
                        ),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggleFlip,
                    onHorizontalDragUpdate: _onDragUpdate,
                    onHorizontalDragEnd: _onDragEnd,
                    child: _flipCard(front, back, dx),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _flipCard(String front, String back, double dx) {
    return AnimatedBuilder(
      animation: _flip,
      builder: (context, _) {
        final angle = _flip.value * math.pi;
        final showBack = angle > math.pi / 2;
        final face = showBack
            ? Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()..rotateY(math.pi),
                child: _face(back, true, dx),
              )
            : _face(front, false, dx);
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0011)
            ..rotateY(angle),
          child: face,
        );
      },
    );
  }

  static double _fontFor(String text) {
    final length = text.runes.length;
    if (length <= 4) return 60;
    if (length <= 8) return 46;
    if (length <= 16) return 36;
    if (length <= 40) return 28;
    return 22;
  }

  Widget _face(String text, bool isBack, double dx) {
    final scheme = _scheme;
    final x = _x;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = isBack ? x.cardBack : scheme.primary;
    final foreground = isBack ? x.cardBackText : scheme.onPrimary;
    final strength = (dx.abs() / 110).clamp(0.0, 1.0).toDouble();
    final swipeKnown = dx > 0;

    final card = Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(40),
        boxShadow: [
          BoxShadow(
            color: (dark ? Colors.black : scheme.primary).withValues(
              alpha: dark ? 0.45 : 0.28,
            ),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(40),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(26, 24, 26, 22),
          child: SizedBox.expand(
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: foreground.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        isBack
                            ? context.l10n.t('ANSWER')
                            : context.l10n.t('QUESTION'),
                        style: TextStyle(
                          color: foreground,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.3,
                        ),
                      ),
                    ),
                    const Spacer(),
                    // The back is the meaning, which the learned voice cannot read.
                    if (JapaneseTts.speakable(text) &&
                        (LearningLanguage.current.isJapanese || !isBack))
                      IconButton(
                        onPressed: () => _speak(text),
                        tooltip: context.l10n.t('Read aloud'),
                        color: foreground,
                        icon: const Icon(Icons.volume_up_rounded, size: 28),
                      ),
                    if (JapaneseTts.speakable(text) &&
                        (LearningLanguage.current.isJapanese || !isBack))
                      SlowSpeakButton(text, small: true),
                  ],
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: JapaneseText(
                        text,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: foreground,
                          fontSize: _fontFor(text),
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
                Text(
                  isBack
                      ? context.l10n.t('Tap to flip back')
                      : context.l10n.t('Tap to reveal the answer'),
                  style: TextStyle(
                    color: foreground.withValues(alpha: 0.7),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // The card itself is cached as a layer while it is dragged or flipped; only
    // the swipe tint is repainted every frame. The structure stays the same
    // whether or not the tint is shown, so the cached layer is never rebuilt.
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: card),
        if (strength > 0)
          Positioned.fill(
            child: IgnorePointer(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(40),
                child: ColoredBox(
                  color: (swipeKnown ? x.know : x.practice).withValues(
                    alpha: 0.6 * strength,
                  ),
                  child: Center(
                    child: Opacity(
                      opacity: strength,
                      child: Icon(
                        swipeKnown
                            ? Icons.check_circle_rounded
                            : Icons.replay_circle_filled_rounded,
                        size: 84,
                        color: swipeKnown ? x.onKnow : x.onPractice,
                      ),
                    ),
                  ),
                ),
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
    final total = _known + _missed;
    final ratio = total == 0 ? 0.0 : _known / total;
    final headline = _reviewMode
        ? (ratio >= 0.8
              ? context.l10n.t('Review complete!')
              : context.l10n.t('Reviews done'))
        : ratio >= 0.9
        ? context.l10n.t('Excellent!')
        : ratio >= 0.6
        ? context.l10n.t('Nice work!')
        : context.l10n.t('Keep going!');

    return EdgeBleed(
      gap: 12,
      builder: (context, bottom) => Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.only(bottom: bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.elasticOut,
                builder: (context, value, child) =>
                    Transform.scale(scale: value, child: child),
                child: ProgressRing(
                  value: ratio,
                  size: 200,
                  strokeWidth: 22,
                  color: scheme.primary,
                  trackColor: scheme.primary.withValues(alpha: 0.15),
                  duration: const Duration(milliseconds: 1100),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${(ratio * 100).round()}%',
                        style: TextStyle(
                          color: scheme.primary,
                          fontSize: 50,
                          height: 1,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _reviewMode
                            ? context.l10n.t('remembered')
                            : context.l10n.t('known'),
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
              Text(headline, style: expressiveHeadline(context, size: 34)),
              const SizedBox(height: 6),
              Text(
                _reviewMode
                    ? context.l10n.t(
                        'You reviewed {cards}. Your next reviews are scheduled.',
                        {
                          'cards': context.l10n.count(
                            '{count} card',
                            '{count} cards',
                            total,
                          ),
                        },
                      )
                    : context.l10n.t('You went through {cards}.', {
                        'cards': context.l10n.count(
                          '{count} card',
                          '{count} cards',
                          total,
                        ),
                      }),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: scheme.primary.withValues(alpha: 0.8),
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: ExpressiveStatTile(
                      icon: Icons.check_circle_rounded,
                      value: _known,
                      label: _reviewMode
                          ? context.l10n.t('Remembered')
                          : context.l10n.t('Known'),
                      background: x.knowContainer,
                      foreground: x.know,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ExpressiveStatTile(
                      icon: Icons.replay_circle_filled_rounded,
                      value: _missed,
                      label: _reviewMode
                          ? context.l10n.t('Again')
                          : context.l10n.t('To practice'),
                      background: x.practiceContainer,
                      foreground: x.practice,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              if (_reviewMode) ...[
                if (_dueTotal > 0) ...[
                  FilledButton.icon(
                    onPressed: () => _startReview(),
                    icon: const Icon(Icons.bolt_rounded, size: 26),
                    label: Text(
                      context.l10n.t('Review {count} more', {
                        'count': _dueTotal,
                      }),
                    ),
                    style: expressivePrimaryButton(context, height: 60),
                  ),
                  const SizedBox(height: 10),
                ],
                FilledButton.icon(
                  onPressed: () {
                    _resetMotion();
                    setState(() => _phase = _Phase.list);
                    _loadSets();
                  },
                  icon: const Icon(Icons.style_rounded),
                  label: Text(context.l10n.t('Back to flashcards')),
                  style: _dueTotal > 0
                      ? expressiveTonalButton(context)
                      : expressivePrimaryButton(context, height: 60),
                ),
              ] else ...[
                if (_missed > 0) ...[
                  FilledButton.icon(
                    onPressed: () => _startSession(ids: List.of(_missedIds)),
                    icon: const Icon(Icons.replay_rounded, size: 26),
                    label: Text(
                      context.l10n.t('Practice {count} missed', {
                        'count': _missed,
                      }),
                    ),
                    style: expressivePrimaryButton(context, height: 60),
                  ),
                  const SizedBox(height: 10),
                ],
                FilledButton.icon(
                  onPressed: () => _startSession(),
                  icon: const Icon(Icons.style_rounded),
                  label: Text(context.l10n.t('Study all again')),
                  style: expressiveTonalButton(context),
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: _back,
                  child: Text(
                    context.l10n.t('Back to set'),
                    style: TextStyle(
                      color: scheme.primary,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
