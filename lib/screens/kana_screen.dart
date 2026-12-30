import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../data/local_learning_store.dart';
import '../kana/kana_data.dart';
import '../kana/kana_session.dart';
import '../kana/kana_strokes.dart';
import '../study/learning_language.dart';
import '../l10n/app_localizations.dart';
import '../study/progress.dart';
import '../study/spaced_repetition.dart';
import '../theme/app_theme.dart';
import '../util/answer_sound.dart';
import '../util/haptics.dart';
import '../util/japanese_tts.dart';
import '../widgets/bouncy_row.dart';
import '../widgets/edge_bleed.dart';
import '../widgets/expressive_components.dart';
import '../widgets/expressive_progress.dart';
import '../widgets/hangul_letter.dart';
import '../widgets/hangul_playground.dart';
import '../widgets/page_morph.dart';
import '../widgets/quiz_widgets.dart';
import '../widgets/stroke_canvas.dart';
import '../widgets/xp_earned_card.dart';

enum _KanaScreenMode {
  overview,
  playground,
  lessonIntro,
  lesson,
  lessonSummary,
  quiz,
  write,
  result,
}

class KanaScreen extends StatefulWidget {
  const KanaScreen({
    required this.store,
    required this.onBack,
    required this.onRecordActivity,
    this.onOpenDictionary,
    this.onOpenDeck,
    this.initialRowId,
    this.initialScript,
    this.onNextLesson,
    super.key,
  });

  final LocalLearningStore store;
  final VoidCallback onBack;
  final VoidCallback onRecordActivity;

  /// Where the Hangul playground sends for the dictionary download.
  final VoidCallback? onOpenDictionary;

  /// Opens the deck a built word was added to.
  final ValueChanged<String>? onOpenDeck;

  /// Opens the trainer at this row, used by kana nodes on the story path.
  final String? initialRowId;

  /// `hiragana` or `katakana`; ignored when [initialRowId] is null.
  final String? initialScript;

  /// Set for kana nodes on the path that have a step after them.
  final VoidCallback? onNextLesson;

  @override
  State<KanaScreen> createState() => _KanaScreenState();
}

class _KanaScreenState extends State<KanaScreen> {
  KanaScript _selectedScript =
      LearningLanguage.current == LearningLanguage.korean
      ? KanaScript.hangul
      : KanaScript.hiragana;
  _KanaScreenMode _mode = _KanaScreenMode.overview;
  int _navDirection = 1;

  Map<String, KanaProgress> _progressMap = {};
  KanaUnlockStatus _unlockStatus = const KanaUnlockStatus(
    unlockedRowIds: {'a'},
    masteredRatioPerRow: {},
  );
  int _dueRecognizeCount = 0;
  int _dueWriteCount = 0;
  bool _loading = true;

  // Active lesson state.
  KanaRow? _activeRow;
  int _lessonIndex = 0;
  DateTime? _lessonStartedAt;

  // Stats shown on the lesson finish page.
  int _lessonCharacters = 0;
  int _lessonStrokes = 0;
  int _lessonSeconds = 0;
  int _lessonMastered = 0;

  // Active recognition quiz state.
  List<KanaSessionItem> _quizItems = [];
  int _quizIndex = 0;
  int? _selectedOptionIndex;
  bool _answered = false;
  int _quizFirstTryCorrect = 0;
  int _quizQuestionCount = 0;
  int _wrongTick = 0;

  // Active writing session state.
  List<Kana> _writeItems = [];
  int _writeIndex = 0;
  int _writeFirstTryCount = 0;
  int _writeErrorTotal = 0;
  bool _writeAdvancing = false;
  bool _writeCharDone = false;

  // Feedback when a locked row is tapped.
  int? _shakeRowIndex;
  int _shakeTick = 0;

  /// True during the questions of a path review.
  bool _reviewQuiz = false;

  /// True while the current writing session is the last step of a lesson.
  bool _lessonWriting = false;
  final Map<String, int> _writeTries = {};

  /// After this many tries a character passes, so nobody gets stuck.
  static const int _maxWriteTries = 3;

  /// Which kind of session the result screen should summarise.
  bool _lastSessionWasWriting = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialScript == 'katakana') {
      _selectedScript = KanaScript.katakana;
    }
    _loadProgress();
  }

  String get _practiceTitle => _selectedScript == KanaScript.hangul
      ? 'Hangul Practice'
      : 'Kana Practice';

  // ------------------------------------------------------------- data

  Future<void> _loadProgress() async {
    // The row tiles need to know which characters can be drawn.
    await KanaStrokes.load();
    final map = await widget.store.getKanaProgress();
    final dueRecognize = await widget.store.getDueKanaCount(
      mode: KanaModes.recognize,
      chars: _scriptChars(_selectedScript),
    );
    final dueWrite = await widget.store.getDueKanaCount(
      mode: KanaModes.write,
      chars: _scriptChars(_selectedScript),
    );

    if (!mounted) return;
    setState(() {
      _progressMap = map;
      _unlockStatus = KanaSessionManager.computeUnlockStatus(
        script: _selectedScript,
        progressMap: map,
      );
      _dueRecognizeCount = dueRecognize;
      _dueWriteCount = dueWrite;
      _loading = false;
    });
    _scheduleInitialRow();
  }

  bool _initialRowHandled = false;

  /// Kana path nodes open the trainer on a specific row. Starts the row lesson
  /// once the progress is loaded. The path already decided that it is open.
  void _scheduleInitialRow() {
    if (_initialRowHandled) return;
    final rowId = widget.initialRowId;
    if (rowId == null) return;
    _initialRowHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (rowId.contains(',')) return _startReview(rowId);
      final row = KanaData.rows.where((row) => row.id == rowId).firstOrNull;
      if (row == null) return;
      _startLesson(row);
    });
  }

  static List<String> _scriptChars(KanaScript script) =>
      KanaData.forScript(script).map((k) => k.char).toList();

  Future<void> _refreshDueCounts() async {
    final chars = _scriptChars(_selectedScript);
    final dueRecognize = await widget.store.getDueKanaCount(
      mode: KanaModes.recognize,
      chars: chars,
    );
    final dueWrite = await widget.store.getDueKanaCount(
      mode: KanaModes.write,
      chars: chars,
    );
    if (!mounted) return;
    setState(() {
      _dueRecognizeCount = dueRecognize;
      _dueWriteCount = dueWrite;
    });
  }

  // ------------------------------------------------------------- navigation

  bool get _fromPath => widget.initialRowId != null;

  /// Leaves a lesson or session: to the path when it was opened from there.
  void _leave() {
    if (_fromPath) {
      widget.onBack();
    } else {
      _goTo(_KanaScreenMode.overview, forward: false);
    }
  }

  /// The arrow at the top and the back button of the phone.
  void _back() {
    Haptics.tap();
    if (_mode == _KanaScreenMode.overview) {
      widget.onBack();
      return;
    }
    final wasSession =
        _mode == _KanaScreenMode.quiz || _mode == _KanaScreenMode.write;
    _leave();
    // Reviews were saved per answer, so refresh the row progress.
    if (wasSession && !_fromPath) unawaited(_loadProgress());
  }

  void _goTo(_KanaScreenMode mode, {bool forward = true}) {
    setState(() {
      _navDirection = forward ? 1 : -1;
      _mode = mode;
    });
  }

  void _switchScript(KanaScript script) {
    if (_selectedScript == script) return;
    Haptics.tap();
    setState(() {
      _selectedScript = script;
      _unlockStatus = KanaSessionManager.computeUnlockStatus(
        script: script,
        progressMap: _progressMap,
      );
    });
    // Due counts are per script, so refresh them in the background.
    unawaited(_refreshDueCounts());
  }

  void _startLesson(KanaRow row) {
    Haptics.tap();
    final items = KanaData.forRow(row.id, _selectedScript);
    if (items.isEmpty) return;
    setState(() {
      _activeRow = row;
      _lessonIndex = 0;
      _lessonStartedAt = DateTime.now();
      _navDirection = 1;
      _mode = _KanaScreenMode.lessonIntro;
    });
    // Warm the stroke cache so the finish page can count strokes immediately.
    unawaited(KanaStrokes.load());
  }

  /// A path review of several rows: reading and listening questions first,
  /// then every character is written.
  void _startReview(String rowIds) {
    final items = KanaData.forRow(rowIds, _selectedScript);
    if (items.isEmpty) return;
    _activeRow = KanaRow(id: rowIds, name: context.l10n.t('Review'), order: 0);
    _lessonStartedAt = DateTime.now();
    _reviewQuiz = true;
    _startQuizSession(items);
  }

  void _beginLesson() {
    Haptics.tap();
    final row = _activeRow;
    if (row == null) return;
    _goTo(_KanaScreenMode.lesson);
    _playKanaAudio(KanaData.forRow(row.id, _selectedScript).first.char);
  }

  /// Every character of a lesson has to be written before it counts as done.
  void _startLessonWriting() {
    final row = _activeRow;
    if (row == null) return;
    _startWritingSession(KanaData.forRow(row.id, _selectedScript));
    setState(() => _lessonWriting = true);
  }

  /// Leaves the lesson on its last page and shows the stats summary.
  Future<void> _finishLesson() async {
    final row = _activeRow;
    if (row == null) return;
    Haptics.success();
    await KanaStrokes.load();
    final items = KanaData.forRow(row.id, _selectedScript);
    var strokes = 0;
    var mastered = 0;
    for (final kana in items) {
      strokes += KanaStrokes.getParsedPaths(kana.char).length;
      final progress = _progressMap['${kana.char}-${KanaModes.recognize}'];
      if (progress != null && progress.isMastered) mastered++;
    }
    final elapsed = _lessonStartedAt == null
        ? 0
        : DateTime.now().difference(_lessonStartedAt!).inSeconds;
    widget.onRecordActivity();
    if (!mounted) return;
    setState(() {
      _writeAdvancing = false;
      _writeCharDone = false;
      _lessonCharacters = items.length;
      _lessonStrokes = strokes;
      _lessonSeconds = elapsed < 1 ? 1 : elapsed;
      _lessonMastered = mastered;
      _navDirection = 1;
      _mode = _KanaScreenMode.lessonSummary;
    });
  }

  void _startRowQuiz(KanaRow row) {
    Haptics.tap();
    final items = KanaData.forRow(row.id, _selectedScript);
    if (items.isEmpty) return;
    _startQuizSession(items);
  }

  void _startRowWriting(KanaRow row) {
    Haptics.tap();
    final items = KanaData.forRow(row.id, _selectedScript);
    if (items.isEmpty) return;
    _startWritingSession(items);
  }

  /// Review items that are due, or the whole script when nothing is due.
  List<Kana> _dueItems(String mode) {
    final due = KanaData.forScript(_selectedScript).where((k) {
      final p = _progressMap['${k.char}-$mode'];
      return p != null && p.isDue();
    }).toList();
    // Nothing due: practise what is open so far, not rows still locked.
    return due.isEmpty
        ? KanaData.forScript(
            _selectedScript,
          ).where((k) => _unlockStatus.isRowUnlocked(k.rowId)).toList()
        : due;
  }

  void _startRecognizeReview() {
    Haptics.tap();
    _startQuizSession(_dueItems(KanaModes.recognize));
  }

  void _startWriteReview() {
    Haptics.tap();
    _startWritingSession(_dueItems(KanaModes.write));
  }

  void _startQuizSession(List<Kana> kanaItems) {
    final sessionItems = KanaSessionManager.createQuizSession(
      items: kanaItems,
      script: _selectedScript,
      unlockedRowIds: _unlockStatus.unlockedRowIds,
    );
    if (sessionItems.isEmpty) return;
    setState(() {
      _quizItems = sessionItems;
      _quizIndex = 0;
      _selectedOptionIndex = null;
      _answered = false;
      _quizFirstTryCorrect = 0;
      _quizQuestionCount = kanaItems.map((k) => k.char).toSet().length;
      _wrongTick = 0;
      _lastSessionWasWriting = false;
      _navDirection = 1;
      _mode = _KanaScreenMode.quiz;
    });
    _playQuestionAudioIfNeeded(sessionItems.first);
  }

  void _startWritingSession(List<Kana> items) {
    // Only the basic characters come with stroke data.
    final kanaItems = items
        .where((kana) => KanaStrokes.hasStrokes(kana.char))
        .toList();
    if (kanaItems.isEmpty) return;
    setState(() {
      _lessonWriting = false;
      _writeTries.clear();
      _writeItems = kanaItems;
      _writeIndex = 0;
      _writeFirstTryCount = 0;
      _writeErrorTotal = 0;
      _writeAdvancing = false;
      _writeCharDone = false;
      _lastSessionWasWriting = true;
      _navDirection = 1;
      _mode = _KanaScreenMode.write;
    });
  }

  // ------------------------------------------------------------- sessions

  String _spoken(String char) =>
      KanaData.forScript(
        _selectedScript,
      ).where((k) => k.char == char).firstOrNull?.spoken ??
      char;

  void _playKanaAudio(String char) {
    unawaited(JapaneseTts.instance.speak(_spoken(char)));
  }

  Widget _reading(Kanji kanji) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      kanji.reading,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: context.scheme.onSurfaceVariant,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  void _playQuestionAudioIfNeeded(KanaSessionItem item) {
    if (item.question.type == KanaQuestionType.audioToChar) {
      _playKanaAudio(item.question.target.char);
    }
  }

  Future<void> _handleOptionSelected(int index) async {
    if (_answered) return;
    final item = _quizItems[_quizIndex];
    final isCorrect = index == item.question.correctIndex;

    item.attempts++;
    if (!isCorrect) {
      item.isFirstAttemptCorrect = false;
    }

    AnswerSound.play(isCorrect);
    if (isCorrect) {
      Haptics.success();
    } else {
      Haptics.warning();
    }

    setState(() {
      _selectedOptionIndex = index;
      _answered = true;
      if (!isCorrect) _wrongTick++;
    });

    if (isCorrect && item.isFirstAttemptCorrect) {
      _quizFirstTryCorrect++;
    }

    // SM-2 review rating for the recognised character. Listening questions
    // also keep recognition in sync so unlocking and row mastery stay current.
    final rating = item.isFirstAttemptCorrect
        ? ReviewRating.good
        : ReviewRating.again;
    final isListening = item.question.type == KanaQuestionType.audioToChar;
    // The miss is already stored. Getting it right right after changes nothing.
    final store = !item.isRepeat || !isCorrect;
    if (store) {
      await widget.store.saveKanaReview(
        char: item.question.target.char,
        mode: isListening ? KanaModes.listening : KanaModes.recognize,
        rating: rating,
      );
    }
    if (store && isListening) {
      await widget.store.saveKanaReview(
        char: item.question.target.char,
        mode: KanaModes.recognize,
        rating: rating,
      );
    }

    // Give the learner a moment to see the result before moving on.
    await Future<void>.delayed(Duration(milliseconds: isCorrect ? 700 : 1100));

    // Left in the meantime, maybe for a new round: this answer is history.
    if (!mounted ||
        _mode != _KanaScreenMode.quiz ||
        _quizIndex >= _quizItems.length ||
        !identical(_quizItems[_quizIndex], item)) {
      return;
    }
    item.isCompleted = true;

    if (!isCorrect) {
      // Re-queue the missed character at the end of the session.
      _quizItems.add(KanaSessionItem(question: item.question, isRepeat: true));
    }

    if (_quizIndex + 1 < _quizItems.length) {
      setState(() {
        _quizIndex++;
        _selectedOptionIndex = null;
        _answered = false;
      });
      _playQuestionAudioIfNeeded(_quizItems[_quizIndex]);
    } else if (_reviewQuiz) {
      _reviewQuiz = false;
      _startLessonWriting();
    } else {
      widget.onRecordActivity();
      await _finishSession();
    }
  }

  /// Called by [StrokeCanvasWriter] once every stroke of a character is drawn.
  Future<void> _handleCharacterWritten(int errors) async {
    if (_writeAdvancing || _writeIndex >= _writeItems.length) return;
    AnswerSound.play(errors == 0);
    setState(() {
      _writeAdvancing = true;
      _writeCharDone = true;
    });

    final round = _writeItems;
    final kana = round[_writeIndex];
    final rating = KanaSessionManager.writeRatingForErrors(errors);
    await widget.store.saveKanaReview(
      char: kana.char,
      mode: KanaModes.write,
      rating: rating,
    );

    if (!mounted || !identical(round, _writeItems)) return;
    _writeErrorTotal += errors;
    if (errors == 0) _writeFirstTryCount++;

    // In a lesson a character with mistakes comes back at the end.
    final tries = _writeTries.update(
      kana.char,
      (n) => n + 1,
      ifAbsent: () => 1,
    );
    if (_lessonWriting && errors > 0 && tries < _maxWriteTries) {
      round.add(kana);
    }

    // Let the finished character stay on screen for a moment.
    await Future<void>.delayed(const Duration(milliseconds: 750));
    if (!mounted ||
        _mode != _KanaScreenMode.write ||
        !identical(round, _writeItems)) {
      return;
    }

    if (_writeIndex + 1 < _writeItems.length) {
      setState(() {
        _writeIndex++;
        _writeAdvancing = false;
        _writeCharDone = false;
      });
    } else if (_lessonWriting) {
      await _loadProgress();
      await _finishLesson();
    } else {
      widget.onRecordActivity();
      await _finishSession();
    }
  }

  Future<void> _finishSession() async {
    await _loadProgress();
    if (!mounted) return;
    setState(() {
      _writeAdvancing = false;
      _writeCharDone = false;
      _navDirection = 1;
      _mode = _KanaScreenMode.result;
    });
  }

  // ------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    final scheme = context.scheme;
    KanaData.germanMeanings = context.l10n.language == AppLanguage.german;
    return ColoredBox(
      color: scheme.surface,
      child: SafeArea(
        child: Column(
          children: [
            _header(),
            Expanded(
              child: PageMorph(
                direction: _navDirection,
                enterFrom: const Offset(0.09, 0),
                scaleFrom: 0.965,
                background: scheme.surface,
                fadeIncoming: false,
                child: KeyedSubtree(
                  key: ValueKey(_mode),
                  child: _loading
                      ? Center(
                          child: CircularProgressIndicator(
                            color: scheme.primary,
                          ),
                        )
                      : switch (_mode) {
                          _KanaScreenMode.overview => _buildOverview(),
                          _KanaScreenMode.playground => HangulPlayground(
                            store: widget.store,
                            onOpenDictionary:
                                widget.onOpenDictionary ?? () {},
                            onOpenDeck: widget.onOpenDeck,
                          ),
                          _KanaScreenMode.lessonIntro => _buildLessonIntro(),
                          _KanaScreenMode.lesson => _buildLesson(),
                          _KanaScreenMode.lessonSummary =>
                            _buildLessonSummary(),
                          _KanaScreenMode.quiz => _buildQuiz(),
                          _KanaScreenMode.write => _buildWrite(),
                          _KanaScreenMode.result => _buildResult(),
                        },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final scheme = context.scheme;
    final l10n = context.l10n;
    final title = switch (_mode) {
      _KanaScreenMode.overview => l10n.t(
        _selectedScript == KanaScript.hangul ? 'Hangul' : 'Kana & Kanji',
      ),
      _KanaScreenMode.playground => l10n.t('Build words'),
      _KanaScreenMode.lessonIntro || _KanaScreenMode.lesson =>
        _activeRow != null ? _rowName(_activeRow!.name) : l10n.t('Lesson'),
      _KanaScreenMode.lessonSummary => l10n.t('Lesson Complete'),
      _KanaScreenMode.quiz => l10n.t(_practiceTitle),
      _KanaScreenMode.write => l10n.t('Write'),
      _KanaScreenMode.result => l10n.t('Session Complete'),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
      child: Row(
        children: [
          ExpressiveRoundButton(
            icon: _mode == _KanaScreenMode.overview
                ? Icons.close_rounded
                : Icons.arrow_back_rounded,
            tooltip: _mode == _KanaScreenMode.overview
                ? l10n.t('Close')
                : l10n.t('Back'),
            onPressed: _back,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AnimatedSwitcher(
              duration: _motion(context, 240),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (current, previous) => Stack(
                alignment: _mode == _KanaScreenMode.overview
                    ? Alignment.centerLeft
                    : Alignment.center,
                children: [...previous, ?current],
              ),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.35),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: Text(
                title,
                key: ValueKey(title),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.primary,
                  fontSize: 23,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
            ),
          ),
          // Hangul is the only script of its course.
          if (_mode == _KanaScreenMode.overview &&
              _selectedScript != KanaScript.hangul) ...[
            const SizedBox(width: 8),
            _ScriptSwitcher(value: _selectedScript, onChanged: _switchScript),
          ] else
            // As wide as the back button side, so the title sits mid-screen.
            const SizedBox(width: 58),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- overview

  Widget _buildOverview() {
    final items = KanaData.forScript(_selectedScript);
    var mastered = 0;
    for (final k in items) {
      final p = _progressMap['${k.char}-${KanaModes.recognize}'];
      if (p != null && p.isMastered) mastered++;
    }
    final ratio = items.isEmpty ? 0.0 : mastered / items.length;

    return EdgeBleed(
      builder: (context, bottom) => ListView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 28 + bottom),
        children: [
          StaggeredEntrance(
            index: 0,
            child: _masteryHero(
              ratio: ratio,
              mastered: mastered,
              total: items.length,
            ),
          ),
          const SizedBox(height: 14),
          StaggeredEntrance(index: 1, child: _sessionButtons()),
          if (_selectedScript == KanaScript.hangul) ...[
            const SizedBox(height: 14),
            StaggeredEntrance(
              index: 2,
              child: HangulBuildCard(
                title: context.l10n.t('Build words'),
                subtitle: context.l10n.t(
                  'Put letters together and see what the word means.',
                ),
                onTap: () {
                  Haptics.tap();
                  _goTo(_KanaScreenMode.playground);
                },
              ),
            ),
          ],
          const SizedBox(height: 20),
          AnimatedSwitcher(
            duration: _motion(context, 300),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.97, end: 1).animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
                child: child,
              ),
            ),
            child: Column(
              key: ValueKey(_selectedScript),
              children: [
                for (final (i, row) in KanaData.rowsFor(
                  _selectedScript,
                ).indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: StaggeredEntrance(
                      index: i + 2,
                      child: _Shake(
                        trigger: _shakeRowIndex == i ? _shakeTick : 0,
                        child: _rowTile(row, i),
                      ),
                    ),
                  ),
                // Required by the licence of the stroke data.
                if (_selectedScript == KanaScript.kanji)
                  Text(
                    'KanjiVG © Ulrich Apel, CC BY-SA 3.0',
                    style: TextStyle(
                      color: context.scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _masteryHero({
    required double ratio,
    required int mastered,
    required int total,
  }) {
    final scheme = context.scheme;
    final l10n = context.l10n;
    final onPrimary = scheme.onPrimary;
    final watermark = _glyph(_selectedScript);
    final title = switch (_selectedScript) {
      KanaScript.hiragana => l10n.t('Hiragana Mastery'),
      KanaScript.katakana => l10n.t('Katakana Mastery'),
      KanaScript.kanji => l10n.t('Kanji Mastery'),
      KanaScript.hangul => l10n.t('Hangul Mastery'),
    };
    final masteredLabel = l10n.t('{mastered} / {total} characters mastered', {
      'mastered': mastered,
      'total': total,
    });
    final percentLabel = '${(ratio * 100).round()}%';
    final hasDue = _dueRecognizeCount > 0 || _dueWriteCount > 0;
    final morph = _motion(context, 380);

    return ClipRRect(
      borderRadius: BorderRadius.circular(34),
      child: Container(
        color: scheme.primary,
        child: Stack(
          children: [
            Positioned(
              right: -16,
              bottom: -58,
              child: AnimatedSwitcher(
                duration: morph,
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.72, end: 1).animate(
                      CurvedAnimation(
                        parent: animation,
                        curve: Curves.easeOutBack,
                        reverseCurve: Curves.easeInCubic,
                      ),
                    ),
                    child: child,
                  ),
                ),
                child: Text(
                  watermark,
                  key: ValueKey(watermark),
                  style: TextStyle(
                    color: onPrimary.withValues(alpha: 0.12),
                    fontSize: 164,
                    height: 1,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
              child: Row(
                children: [
                  ProgressRing(
                    value: ratio,
                    size: 88,
                    color: onPrimary,
                    trackColor: onPrimary.withValues(alpha: 0.22),
                    strokeWidth: 10,
                    child: AnimatedSwitcher(
                      duration: _motion(context, 320),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.8, end: 1).animate(
                            CurvedAnimation(
                              parent: animation,
                              curve: Curves.easeOutCubic,
                            ),
                          ),
                          child: child,
                        ),
                      ),
                      child: Text(
                        percentLabel,
                        key: ValueKey(percentLabel),
                        style: TextStyle(
                          color: onPrimary,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnimatedSwitcher(
                          duration: _motion(context, 300),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          layoutBuilder: (current, previous) => Stack(
                            alignment: Alignment.centerLeft,
                            children: <Widget>[...previous, ?current],
                          ),
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position: Tween<Offset>(
                                    begin: const Offset(0, 0.45),
                                    end: Offset.zero,
                                  ).animate(animation),
                                  child: child,
                                ),
                              ),
                          child: Text(
                            title,
                            key: ValueKey(title),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: onPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        AnimatedSwitcher(
                          duration: _motion(context, 260),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          layoutBuilder: (current, previous) => Stack(
                            alignment: Alignment.centerLeft,
                            children: <Widget>[...previous, ?current],
                          ),
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position: Tween<Offset>(
                                    begin: const Offset(0, 0.35),
                                    end: Offset.zero,
                                  ).animate(animation),
                                  child: child,
                                ),
                              ),
                          child: Text(
                            masteredLabel,
                            key: ValueKey(masteredLabel),
                            style: TextStyle(
                              color: onPrimary.withValues(alpha: 0.78),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        AnimatedSize(
                          duration: _motion(context, 300),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topLeft,
                          child: hasDue
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: AnimatedSwitcher(
                                    duration: _motion(context, 260),
                                    switchInCurve: Curves.easeOutCubic,
                                    switchOutCurve: Curves.easeInCubic,
                                    layoutBuilder: (current, previous) => Stack(
                                      alignment: Alignment.centerLeft,
                                      children: <Widget>[...previous, ?current],
                                    ),
                                    transitionBuilder: (child, animation) =>
                                        FadeTransition(
                                          opacity: animation,
                                          child: ScaleTransition(
                                            scale: Tween<double>(
                                              begin: 0.85,
                                              end: 1,
                                            ).animate(animation),
                                            child: child,
                                          ),
                                        ),
                                    child: Wrap(
                                      key: ValueKey(
                                        'due-$_dueRecognizeCount-$_dueWriteCount',
                                      ),
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        if (_dueRecognizeCount > 0)
                                          ExpressiveMiniChip(
                                            icon: Icons.school_rounded,
                                            value: _dueRecognizeCount,
                                            foreground: onPrimary,
                                            background: onPrimary.withValues(
                                              alpha: 0.18,
                                            ),
                                          ),
                                        if (_dueWriteCount > 0)
                                          ExpressiveMiniChip(
                                            icon: Icons.draw_rounded,
                                            value: _dueWriteCount,
                                            foreground: onPrimary,
                                            background: onPrimary.withValues(
                                              alpha: 0.18,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Row names are stored in English, such as "A-Row (あ/ア)" or "Vowels 2".
  String _rowName(String name) {
    final l10n = context.l10n;
    final row = RegExp(r'^(\w+)-Row (.*)$').firstMatch(name);
    if (row != null) return '${l10n.t('{row}-Row', {'row': row[1]})} ${row[2]}';
    final group = RegExp(r'^(.*) (\d+)$').firstMatch(name);
    if (group != null) return '${l10n.t(group[1]!)} ${group[2]}';
    return l10n.t(name);
  }

  Widget _sessionButtons() {
    final scheme = context.scheme;
    final x = context.x;
    final l10n = context.l10n;
    final reviewLabel = _dueRecognizeCount > 0
        ? l10n.t('Review ({count})', {'count': _dueRecognizeCount})
        : l10n.t('Practice All');
    final writeLabel = _dueWriteCount > 0
        ? '${l10n.t('Write')} ($_dueWriteCount)'
        : l10n.t('Write');

    return BouncyRow(
      children: [
        ConnectedGroupButton(
          label: reviewLabel,
          icon: Icons.school_rounded,
          background: scheme.primary,
          foreground: scheme.onPrimary,
          leading: true,
          onTap: _startRecognizeReview,
        ),
        ConnectedGroupButton(
          label: writeLabel,
          icon: Icons.draw_rounded,
          background: x.tileAlt,
          foreground: x.ink,
          leading: false,
          onTap: _startWriteReview,
        ),
      ],
    );
  }

  Widget _rowTile(KanaRow row, int index) {
    final scheme = context.scheme;
    final x = context.x;
    final unlocked = _unlockStatus.isRowUnlocked(row.id);
    final ratio = _unlockStatus.masteredRatioPerRow[row.id] ?? 0.0;
    final kanaList = KanaData.forRow(row.id, _selectedScript);
    final even = index.isEven;
    final radius = BorderRadius.only(
      topLeft: Radius.circular(even ? 30 : 14),
      topRight: Radius.circular(even ? 14 : 30),
      bottomLeft: Radius.circular(even ? 14 : 30),
      bottomRight: Radius.circular(even ? 30 : 14),
    );

    return ExpressiveTile(
      color: unlocked ? x.tile : x.tile.withValues(alpha: 0.55),
      radius: radius,
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
      onTap: () {
        if (unlocked) {
          _startLesson(row);
        } else {
          Haptics.warning();
          setState(() {
            _shakeRowIndex = index;
            _shakeTick++;
          });
        }
      },
      child: Row(
        children: [
          ProgressRing(
            value: unlocked ? ratio : 0,
            size: 46,
            color: unlocked ? scheme.primary : scheme.outlineVariant,
            trackColor: unlocked
                ? scheme.primary.withValues(alpha: 0.16)
                : scheme.outlineVariant.withValues(alpha: 0.25),
            strokeWidth: 5,
            child: unlocked
                ? Text(
                    kanaList.isEmpty ? '' : kanaList.first.char,
                    style: TextStyle(
                      color: scheme.primary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  )
                : Icon(
                    Icons.lock_rounded,
                    size: 17,
                    color: scheme.onSurfaceVariant,
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _rowName(row.name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: unlocked ? x.ink : scheme.onSurfaceVariant,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  kanaList.map((k) => k.char).join(' '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: unlocked
                        ? scheme.primary
                        : scheme.onSurfaceVariant.withValues(alpha: 0.7),
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (unlocked) ...[
            const SizedBox(width: 4),
            _RowAction(
              icon: Icons.menu_book_rounded,
              tooltip: context.l10n.t('Lesson'),
              onPressed: () => _startLesson(row),
            ),
            _RowAction(
              icon: Icons.play_arrow_rounded,
              tooltip: context.l10n.t(_practiceTitle),
              onPressed: () => _startRowQuiz(row),
            ),
            if (kanaList.any((kana) => KanaStrokes.hasStrokes(kana.char)))
              _RowAction(
                icon: Icons.draw_rounded,
                tooltip: context.l10n.t('Write'),
                onPressed: () => _startRowWriting(row),
                filled: true,
              ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------- lesson

  /// All characters of the lesson at a glance, before going through them.
  Widget _buildLessonIntro() {
    final scheme = context.scheme;
    final row = _activeRow;
    if (row == null) return const SizedBox.shrink();
    final items = KanaData.forRow(row.id, _selectedScript);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      StaggeredEntrance(
                        index: i,
                        child: Container(
                          width: 104,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          decoration: BoxDecoration(
                            color: context.x.tile,
                            borderRadius: BorderRadius.circular(28),
                          ),
                          child: Column(
                            children: [
                              Text(
                                items[i].char,
                                style: const TextStyle(fontSize: 40),
                              ),
                              Text(
                                items[i].romaji,
                                style: TextStyle(
                                  color: scheme.primary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _beginLesson,
            icon: const Icon(Icons.arrow_forward_rounded),
            label: Text(context.l10n.t('Start')),
            style: expressivePrimaryButton(context, height: 60),
          ),
        ],
      ),
    );
  }

  Widget _buildLesson() {
    final scheme = context.scheme;
    final row = _activeRow;
    if (row == null) return const SizedBox.shrink();
    final items = KanaData.forRow(row.id, _selectedScript);
    final item = items[_lessonIndex];
    final isLast = _lessonIndex + 1 >= items.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: WavyProgressIndicator(
                  value: (_lessonIndex + 1) / items.length,
                  color: scheme.primary,
                  trackColor: scheme.primary.withValues(alpha: 0.18),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${_lessonIndex + 1} / ${items.length}',
                style: TextStyle(
                  color: scheme.primary,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          Expanded(
            child: Center(
              child: AnimatedSwitcher(
                duration: _motion(context, 320),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) {
                  final curved = CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  );
                  return FadeTransition(
                    opacity: curved,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.9, end: 1).animate(curved),
                      child: child,
                    ),
                  );
                },
                child: Container(
                  key: ValueKey(item.char),
                  margin: const EdgeInsets.symmetric(vertical: 16),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 40,
                    vertical: 26,
                  ),
                  decoration: BoxDecoration(
                    color: context.x.tile,
                    borderRadius: BorderRadius.circular(38),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (KanaStrokes.hasStrokes(item.char))
                        StrokeCanvasPreview(
                          key: ValueKey('preview-${item.char}'),
                          char: item.char,
                          size: 176,
                          showNumbers: true,
                        )
                      else
                        // No stroke order for these, so show the character.
                        SizedBox.square(
                          dimension: 176,
                          child: FittedBox(
                            child: Text(
                              item.char,
                              style: TextStyle(
                                color: context.x.ink,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Text(
                        item.romaji,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: scheme.primary,
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      if (item is Kanji) _reading(item),
                      const SizedBox(height: 10),
                      IconButton.filledTonal(
                        onPressed: () => _playKanaAudio(item.char),
                        iconSize: 26,
                        icon: const Icon(Icons.volume_up_rounded),
                        tooltip: context.l10n.t('Pronounce'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              ExpressiveRoundButton(
                icon: Icons.arrow_back_rounded,
                tooltip: context.l10n.t('Back'),
                onPressed: _lessonIndex > 0
                    ? () {
                        Haptics.tap();
                        final next = _lessonIndex - 1;
                        setState(() => _lessonIndex = next);
                        _playKanaAudio(items[next].char);
                      }
                    : null,
              ),
              Expanded(
                child: Center(
                  child: AnimatedSwitcher(
                    duration: _motion(context, 260),
                    transitionBuilder: (child, animation) => ScaleTransition(
                      scale: animation,
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                    child: isLast
                        ? SizedBox(
                            key: const ValueKey('finish-cta'),
                            width: 150,
                            child: FilledButton.icon(
                              onPressed: () {
                                Haptics.tap();
                                _startLessonWriting();
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: scheme.primary,
                                foregroundColor: scheme.onPrimary,
                                minimumSize: const Size.fromHeight(48),
                                shape: const StadiumBorder(),
                                textStyle: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              icon: const Icon(Icons.draw_rounded, size: 20),
                              label: Text(context.l10n.t('Write')),
                            ),
                          )
                        : const SizedBox.shrink(key: ValueKey('no-cta')),
                  ),
                ),
              ),
              ExpressiveRoundButton(
                icon: isLast
                    ? Icons.check_rounded
                    : Icons.arrow_forward_rounded,
                tooltip: isLast
                    ? context.l10n.t('Done')
                    : context.l10n.t('Lesson'),
                onPressed: () {
                  Haptics.tap();
                  if (!isLast) {
                    final next = _lessonIndex + 1;
                    setState(() => _lessonIndex = next);
                    _playKanaAudio(items[next].char);
                  } else {
                    unawaited(_finishLesson());
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- lesson finish

  Widget _buildLessonSummary() {
    final scheme = context.scheme;
    final x = context.x;
    final l10n = context.l10n;
    final row = _activeRow;
    final ratio = _lessonCharacters == 0
        ? 0.0
        : (_lessonMastered / _lessonCharacters).clamp(0.0, 1.0).toDouble();

    return EdgeBleed(
      builder: (context, bottom) => Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 8, 24, 28 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StaggeredEntrance(
                index: 0,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.5, end: 1),
                  duration: _motion(context, 750),
                  curve: Curves.elasticOut,
                  builder: (context, scale, child) =>
                      Transform.scale(scale: scale, child: child),
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.school_rounded,
                      size: 48,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              StaggeredEntrance(
                index: 1,
                child: Text(
                  l10n.t('Lesson Complete'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: scheme.primary,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              StaggeredEntrance(
                index: 2,
                child: Text(
                  row == null ? '' : _rowName(row.name),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              XpEarnedCard(store: widget.store, earned: Xp.kana),
              StaggeredEntrance(
                index: 3,
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ExpressiveStatTile(
                          icon: Icons.abc_rounded,
                          value: _lessonCharacters,
                          label: l10n.t('Characters'),
                          background: x.tile,
                          foreground: scheme.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ExpressiveStatTile(
                          icon: Icons.gesture_rounded,
                          value: _lessonStrokes,
                          label: l10n.t('Strokes'),
                          background: x.tileAlt,
                          foreground: x.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              StaggeredEntrance(
                index: 3,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: x.tile,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        l10n.t('Time'),
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _formatLessonTime(_lessonSeconds),
                        style: TextStyle(
                          color: scheme.primary,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              StaggeredEntrance(
                index: 4,
                child: Column(
                  children: [
                    Text(
                      l10n.t('{mastered} / {total} characters mastered', {
                        'mastered': _lessonMastered,
                        'total': _lessonCharacters,
                      }),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    WavyProgressIndicator(
                      value: ratio,
                      color: scheme.primary,
                      trackColor: scheme.primary.withValues(alpha: 0.18),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              StaggeredEntrance(
                index: 5,
                child: BouncyRow(
                  children: [
                    ConnectedGroupButton(
                      label: l10n.t(_practiceTitle),
                      icon: Icons.school_rounded,
                      background: scheme.primary,
                      foreground: scheme.onPrimary,
                      leading: true,
                      onTap: () {
                        if (row != null) _startRowQuiz(row);
                      },
                    ),
                    ConnectedGroupButton(
                      label: l10n.t('Write'),
                      icon: Icons.draw_rounded,
                      background: x.tileAlt,
                      foreground: x.ink,
                      leading: false,
                      onTap: () {
                        if (row != null) _startRowWriting(row);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (widget.onNextLesson != null) ...[
                _nextLessonButton(),
                const SizedBox(height: 12),
              ],
              StaggeredEntrance(
                index: 6,
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () {
                      Haptics.tap();
                      _leave();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.primary,
                      side: BorderSide(
                        color: scheme.primary.withValues(alpha: 0.35),
                      ),
                      minimumSize: const Size.fromHeight(52),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    child: Text(
                      l10n.t(_fromPath ? 'Back to Path' : 'Back to Overview'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _nextLessonButton() => FilledButton.icon(
    onPressed: () {
      Haptics.tap();
      widget.onNextLesson!();
    },
    icon: const Icon(Icons.arrow_forward_rounded),
    label: Text(context.l10n.t('Next lesson')),
    style: expressivePrimaryButton(context, height: 60),
  );

  // ------------------------------------------------------------- quiz

  Widget _buildQuiz() {
    final scheme = context.scheme;
    final l10n = context.l10n;
    final x = context.x;
    if (_quizItems.isEmpty || _quizIndex >= _quizItems.length) {
      return const SizedBox.shrink();
    }
    final sessionItem = _quizItems[_quizIndex];
    final q = sessionItem.question;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: WavyProgressIndicator(
                  value: (_quizIndex + 1) / _quizItems.length,
                  color: scheme.primary,
                  trackColor: scheme.primary.withValues(alpha: 0.18),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${_quizIndex + 1} / ${_quizItems.length}',
                style: TextStyle(
                  color: scheme.primary,
                  fontSize: 15,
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
                value: _quizFirstTryCorrect,
                foreground: x.know,
                background: x.knowContainer,
              ),
              const SizedBox(width: 8),
              ExpressiveMiniChip(
                icon: Icons.replay_rounded,
                value: (_quizQuestionCount - _quizFirstTryCorrect).clamp(
                  0,
                  _quizQuestionCount,
                ),
                foreground: x.practice,
                background: x.practiceContainer,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: AnimatedSwitcher(
              duration: _motion(context, 280),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                final curved = CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                );
                return FadeTransition(
                  opacity: curved,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
                    child: child,
                  ),
                );
              },
              child: Container(
                key: ValueKey('prompt-$_quizIndex'),
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: x.tile,
                  borderRadius: BorderRadius.circular(36),
                  border: Border.all(
                    color: scheme.primary.withValues(alpha: 0.08),
                  ),
                ),
                child: Center(child: _quizPrompt(q, l10n)),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _Shake(
            trigger: _wrongTick,
            child: AnimatedSwitcher(
              duration: _motion(context, 260),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.08),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: _optionsGrid(q, key: ValueKey('options-$_quizIndex')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _quizPrompt(KanaQuestion q, AppLocalizations l10n) {
    final scheme = context.scheme;
    if (q.type == KanaQuestionType.charToRomaji) {
      return Text(
        q.target.char,
        style: TextStyle(
          color: scheme.onSurface,
          fontSize: 92,
          height: 1.05,
          fontWeight: FontWeight.w900,
        ),
      );
    }
    if (q.type == KanaQuestionType.romajiToChar) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.t('Select character for:'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            q.target.romaji,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: scheme.primary,
              fontSize: 48,
              height: 1.05,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(width: 68),
            IconButton.filled(
              iconSize: 44,
              style: IconButton.styleFrom(
                fixedSize: const Size(84, 84),
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
              ),
              onPressed: () => _playKanaAudio(q.target.char),
              icon: const Icon(Icons.volume_up_rounded),
            ),
            const SizedBox(width: 12),
            SlowSpeakButton(q.target.spoken),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          l10n.t('Tap to listen again'),
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _optionsGrid(KanaQuestion q, {Key? key}) {
    return GridView.count(
      key: key,
      crossAxisCount: 2,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 2.15,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: List.generate(q.options.length, (idx) {
        return _OptionCard(
          label: q.options[idx],
          answered: _answered,
          correct: idx == q.correctIndex,
          selected: _selectedOptionIndex == idx,
          onTap: () => _handleOptionSelected(idx),
        );
      }),
    );
  }

  // ------------------------------------------------------------- write

  Widget _buildWrite() {
    final scheme = context.scheme;
    final x = context.x;
    final l10n = context.l10n;
    if (_writeItems.isEmpty || _writeIndex >= _writeItems.length) {
      return const SizedBox.shrink();
    }
    final kana = _writeItems[_writeIndex];

    return LayoutBuilder(
      builder: (context, constraints) {
        final canvasSize = (constraints.maxWidth - 40).clamp(160.0, 300.0);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 26),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: WavyProgressIndicator(
                      value: _writeIndex / _writeItems.length,
                      color: scheme.primary,
                      trackColor: scheme.primary.withValues(alpha: 0.18),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${_writeIndex + 1} / ${_writeItems.length}',
                    style: TextStyle(
                      color: scheme.primary,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  ExpressiveMiniChip(
                    icon: Icons.check_rounded,
                    value: _writeFirstTryCount,
                    foreground: x.know,
                    background: x.knowContainer,
                  ),
                  const SizedBox(width: 8),
                  ExpressiveMiniChip(
                    icon: Icons.replay_rounded,
                    value: _writeErrorTotal,
                    foreground: x.practice,
                    background: x.practiceContainer,
                  ),
                  const Spacer(),
                  IconButton.filledTonal(
                    onPressed: () => _playKanaAudio(kana.char),
                    icon: const Icon(Icons.volume_up_rounded),
                    tooltip: l10n.t('Pronounce'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                kana.romaji,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: scheme.primary,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              if (kana is Kanji) _reading(kana),
              const SizedBox(height: 14),
              Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedSwitcher(
                    duration: _motion(context, 340),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) {
                      final curved = CurvedAnimation(
                        parent: animation,
                        curve: Curves.easeOutCubic,
                      );
                      return FadeTransition(
                        opacity: curved,
                        child: ScaleTransition(
                          scale: Tween<double>(
                            begin: 0.92,
                            end: 1,
                          ).animate(curved),
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.06),
                              end: Offset.zero,
                            ).animate(curved),
                            child: child,
                          ),
                        ),
                      );
                    },
                    child: StrokeCanvasWriter(
                      key: ValueKey('writer-$_writeIndex-${kana.char}'),
                      // A repeat gets the next stroke highlighted.
                      alwaysHint: (_writeTries[kana.char] ?? 0) > 0,
                      char: kana.char,
                      size: canvasSize,
                      onCompleted: _handleCharacterWritten,
                    ),
                  ),
                  IgnorePointer(
                    child: AnimatedScale(
                      scale: _writeCharDone ? 1 : 0,
                      duration: _motion(context, 280),
                      curve: Curves.easeOutBack,
                      child: AnimatedOpacity(
                        opacity: _writeCharDone ? 1 : 0,
                        duration: _motion(context, 180),
                        child: Container(
                          width: canvasSize * 0.6,
                          height: canvasSize * 0.6,
                          decoration: BoxDecoration(
                            color: x.knowContainer.withValues(alpha: 0.94),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            size: canvasSize * 0.34,
                            color: x.know,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------- result

  Widget _buildResult() {
    final scheme = context.scheme;
    final x = context.x;
    final l10n = context.l10n;
    final total = _lastSessionWasWriting
        ? _writeItems.length
        : _quizQuestionCount;
    final correct = _lastSessionWasWriting
        ? _writeFirstTryCount
        : _quizFirstTryCorrect;
    final mistakes = _lastSessionWasWriting
        ? _writeErrorTotal
        : (total - correct).clamp(0, total);

    return EdgeBleed(
      builder: (context, bottom) => Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(28, 28, 28, 28 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StaggeredEntrance(
                index: 0,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.5, end: 1),
                  duration: _motion(context, 750),
                  curve: Curves.elasticOut,
                  builder: (context, scale, child) =>
                      Transform.scale(scale: scale, child: child),
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: x.knowContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.emoji_events_rounded,
                      size: 50,
                      color: x.know,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              StaggeredEntrance(
                index: 1,
                child: Text(
                  l10n.t('Great Job!'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: scheme.primary,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              StaggeredEntrance(
                index: 2,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: correct.toDouble()),
                      duration: _motion(context, 900),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) => Text(
                        '${value.round()}',
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 54,
                          height: 1,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -1,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '/ $total',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 30,
                          height: 1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              StaggeredEntrance(
                index: 3,
                child: Text(
                  l10n.t(
                    _lastSessionWasWriting
                        ? '{correct} / {total} written without mistakes'
                        : '{correct} / {total} correct on first try',
                    {'correct': correct, 'total': total},
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              StaggeredEntrance(
                index: 4,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ExpressiveMiniChip(
                      icon: Icons.check_rounded,
                      value: correct,
                      foreground: x.know,
                      background: x.knowContainer,
                    ),
                    const SizedBox(width: 8),
                    ExpressiveMiniChip(
                      icon: Icons.replay_rounded,
                      value: mistakes,
                      foreground: x.practice,
                      background: x.practiceContainer,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              XpEarnedCard(store: widget.store, earned: Xp.kana),
              if (widget.onNextLesson != null) ...[
                _nextLessonButton(),
                const SizedBox(height: 12),
              ],
              StaggeredEntrance(
                index: 5,
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      Haptics.tap();
                      _leave();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.primary,
                      foregroundColor: scheme.onPrimary,
                      minimumSize: const Size.fromHeight(60),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    child: Text(
                      l10n.t(_fromPath ? 'Back to Path' : 'Back to Overview'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- widgets

String _glyph(KanaScript script) => switch (script) {
  KanaScript.hiragana => 'あ',
  KanaScript.katakana => 'ア',
  KanaScript.kanji => '字',
  KanaScript.hangul => '한',
};

/// Animated Hiragana/Katakana/Kanji switch. The highlight is a pill that slides and
/// morphs between the two options, and each label pops while it is selected.
class _ScriptSwitcher extends StatelessWidget {
  const _ScriptSwitcher({required this.value, required this.onChanged});

  final KanaScript value;
  final ValueChanged<KanaScript> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final duration = _motion(context, 260);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.x.tileAlt,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final script in const [
            KanaScript.hiragana,
            KanaScript.katakana,
            KanaScript.kanji,
          ])
            Semantics(
              selected: value == script,
              button: true,
              label: switch (script) {
                KanaScript.hiragana => 'Hiragana',
                KanaScript.katakana => 'Katakana',
                KanaScript.kanji => 'Kanji',
                KanaScript.hangul => 'Hangul',
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(script),
                child: AnimatedContainer(
                  duration: duration,
                  curve: Curves.easeOutBack,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: value == script
                        ? scheme.primary
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: AnimatedDefaultTextStyle(
                    duration: duration,
                    style: TextStyle(
                      color: value == script
                          ? scheme.onPrimary
                          : scheme.onSurfaceVariant,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      height: 1,
                    ),
                    child: Text(_glyph(script)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Compact icon button used in the row tiles so three actions fit on the
/// 402-point design canvas.
class _RowAction extends StatelessWidget {
  const _RowAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.filled = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final style = IconButton.styleFrom(
      minimumSize: const Size(36, 36),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      backgroundColor: filled
          ? scheme.primary
          : scheme.primary.withValues(alpha: 0.1),
      foregroundColor: filled ? scheme.onPrimary : scheme.primary,
    );
    return Padding(
      padding: const EdgeInsets.only(left: 3),
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        iconSize: 19,
        style: style,
        icon: Icon(icon),
      ),
    );
  }
}

/// Answer card for the recognition quiz: presses shrink and round the shape,
/// the correct answer pops and tinted icons slide in after answering.
class _OptionCard extends StatefulWidget {
  const _OptionCard({
    required this.label,
    required this.answered,
    required this.correct,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool answered;
  final bool correct;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_OptionCard> createState() => _OptionCardState();
}

class _OptionCardState extends State<_OptionCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final x = context.x;
    final scheme = context.scheme;

    var background = context.x.tile;
    var foreground = x.ink;
    IconData? trailing;
    var borderColor = Colors.transparent;

    if (widget.answered) {
      if (widget.correct) {
        background = x.knowContainer;
        foreground = x.know;
        trailing = Icons.check_circle_rounded;
        borderColor = x.know.withValues(alpha: 0.55);
      } else if (widget.selected) {
        background = x.practiceContainer;
        foreground = x.practice;
        trailing = Icons.cancel_rounded;
        borderColor = x.practice.withValues(alpha: 0.55);
      } else {
        foreground = scheme.onSurfaceVariant.withValues(alpha: 0.55);
      }
    }

    final scale = _pressed
        ? 0.96
        : (widget.answered && widget.correct ? 1.02 : 1.0);

    return Semantics(
      selected: widget.selected,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: scale,
          duration: _motion(context, 180),
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: _motion(context, 220),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(_pressed ? 18 : 26),
              border: Border.all(color: borderColor, width: 2),
            ),
            child: Center(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    // Kanji meanings can be long, so they shrink to fit.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  AnimatedSize(
                    duration: _motion(context, 200),
                    curve: Curves.easeOutCubic,
                    child: trailing == null
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Icon(trailing, size: 22, color: foreground),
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

/// Small horizontal wobble used for a wrong answer and for locked rows.
class _Shake extends StatefulWidget {
  const _Shake({required this.trigger, required this.child});

  /// Change this value to replay the animation.
  final int trigger;
  final Widget child;

  @override
  State<_Shake> createState() => _ShakeState();
}

class _ShakeState extends State<_Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.of(context).disableAnimations;
  }

  @override
  void didUpdateWidget(covariant _Shake oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trigger != widget.trigger && !_reduceMotion) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        final dx = math.sin(t * math.pi * 5) * 8 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: widget.child,
    );
  }
}

/// Motion duration that collapses to zero when the system asks to reduce
/// motion.
Duration _motion(BuildContext context, int milliseconds) =>
    MediaQuery.of(context).disableAnimations
    ? Duration.zero
    : Duration(milliseconds: milliseconds);

/// Formats lesson time as `m:ss`.
String _formatLessonTime(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final minutes = safe ~/ 60;
  final rest = safe % 60;
  return '$minutes:${rest.toString().padLeft(2, '0')}';
}
