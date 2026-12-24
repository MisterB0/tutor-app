// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../path/curriculum.dart';
import '../path/path_models.dart';
import '../path/path_progress.dart';
import '../path/path_settings.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/haptics.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/expressive_components.dart';
import '../widgets/expressive_progress.dart';
import '../widgets/path_track.dart';

/// The guided learning path: unit cards and their nodes, with the current node
/// scrolled into view on open.
class PathScreen extends StatefulWidget {
  const PathScreen({
    required this.curriculum,
    required this.snapshot,
    required this.mode,
    required this.onModeChanged,
    required this.onOpenMenu,
    required this.onOpenStreak,
    required this.onStartKana,
    this.onStartLesson,
    this.onStartReview,
    this.onSkipToUnit,
    this.streakCount,
    this.showPersonalizationOff = false,
    this.preparingNext = false,
    this.onOpenModelPicker,
    super.key,
  });

  final PathCurriculum curriculum;
  final PathSnapshot snapshot;
  final HomeMode mode;
  final ValueChanged<HomeMode> onModeChanged;
  final VoidCallback onOpenMenu;
  final VoidCallback onOpenStreak;
  final void Function(PathNode node) onStartKana;

  /// Null while the lesson player is not available yet: the preview sheet then
  /// only lists the lesson content.
  final void Function(PathNode node)? onStartLesson;

  /// Starts an adaptive review session for [words] with the given title.
  final void Function(List<PathWord> words, String title)? onStartReview;
  final ValueChanged<PathUnit>? onSkipToUnit;
  final int? streakCount;

  /// Shown as a subtle chip when no local model is installed.
  final bool showPersonalizationOff;

  /// Shown as a subtle chip while the next lesson is written in the background.
  final bool preparingNext;
  final VoidCallback? onOpenModelPicker;

  @override
  State<PathScreen> createState() => _PathScreenState();
}

class _PathScreenState extends State<PathScreen> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _currentKey = GlobalKey();
  bool _scrolledToCurrent = false;
  bool _sheetOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToCurrent());
  }

  @override
  void didUpdateWidget(covariant PathScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshot.current?.node.id !=
        widget.snapshot.current?.node.id) {
      _scrolledToCurrent = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToCurrent());
    }
  }

  void _scrollToCurrent() {
    if (_scrolledToCurrent || !mounted) return;
    final nodeContext = _currentKey.currentContext;
    if (nodeContext == null) return;
    _scrolledToCurrent = true;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    Scrollable.ensureVisible(
      nodeContext,
      alignment: 0.38,
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 680),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _openNode(PathNodeSnapshot snapshot) async {
    if (_sheetOpen) return;
    if (snapshot.isLocked) {
      Haptics.tap();
      _sheetOpen = true;
      try {
        await _showLockedSheet();
      } finally {
        _sheetOpen = false;
      }
      return;
    }
    Haptics.tap();
    if (snapshot.node.isKana) {
      widget.onStartKana(snapshot.node);
    } else {
      _sheetOpen = true;
      try {
        await _showLessonPreview(snapshot.node);
      } finally {
        _sheetOpen = false;
      }
    }
  }

  Future<void> _showLessonPreview(PathNode node) {
    final words = widget.curriculum.wordsFor(node);
    final grammar = widget.curriculum.grammarFor(node);
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final scheme = sheetContext.scheme;
        final x = ExpressiveColors.of(sheetContext);
        final unit = widget.curriculum.unitById(node.unitId);
        final start = widget.onStartLesson;
        return Container(
          margin: const EdgeInsets.all(ExpressiveMetrics.spacingM),
          padding: const EdgeInsets.fromLTRB(
            ExpressiveMetrics.pageHorizontal,
            ExpressiveMetrics.spacingM,
            ExpressiveMetrics.pageHorizontal,
            ExpressiveMetrics.pageHorizontal,
          ),
          constraints: const BoxConstraints(maxHeight: 560),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: ExpressiveMetrics.borderRadiusXL,
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(
                        bottom: ExpressiveMetrics.spacingM,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.outlineVariant,
                        borderRadius: ExpressiveMetrics.borderRadiusPill,
                      ),
                    ),
                  ),
                  if (unit != null)
                    Text(
                      sheetContext.l10n
                          .t('Unit {number}', {'number': unit.order})
                          .toUpperCase(),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                  const SizedBox(height: 2),
                  Text(
                    node.title,
                    style: TextStyle(
                      color: x.ink,
                      fontSize: 22,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (node.isReview)
                    Padding(
                      padding: const EdgeInsets.only(
                        top: ExpressiveMetrics.spacingXS,
                      ),
                      child: Text(
                        sheetContext.l10n.t('Review'),
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (words.isNotEmpty) ...[
                    const SizedBox(height: ExpressiveMetrics.spacingL),
                    Text(
                      sheetContext.l10n.t('Words'),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: ExpressiveMetrics.spacingS),
                    for (final word in words)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: word.writing,
                                      style: TextStyle(
                                        color: x.ink,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (word.reading.isNotEmpty &&
                                        word.reading != word.writing)
                                      TextSpan(
                                        text: '  ${word.reading}',
                                        style: TextStyle(
                                          color: scheme.onSurfaceVariant,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: ExpressiveMetrics.spacingM),
                            Flexible(
                              child: Text(
                                word.meaning,
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 12,
                                  height: 1.35,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  if (grammar.isNotEmpty) ...[
                    const SizedBox(height: ExpressiveMetrics.spacingL),
                    Text(
                      sheetContext.l10n.t('Grammar'),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: ExpressiveMetrics.spacingXS),
                    for (final point in grammar)
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: ExpressiveMetrics.spacingS,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              point.title,
                              style: TextStyle(
                                color: x.ink,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              point.explanation,
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 12,
                                height: 1.4,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  const SizedBox(height: ExpressiveMetrics.spacingL),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: start == null
                          ? () => Navigator.of(sheetContext).pop()
                          : () {
                              Navigator.of(sheetContext).pop();
                              start(node);
                            },
                      style: expressivePrimaryButton(sheetContext),
                      child: Text(
                        start == null
                            ? sheetContext.l10n.t('Close')
                            : widget.snapshot.snapshotFor(node.id)?.isDone ==
                                  true
                            ? sheetContext.l10n.t('Practice Lesson')
                            : sheetContext.l10n.t('Start lesson'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showLockedSheet() {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final scheme = sheetContext.scheme;
        final x = ExpressiveColors.of(sheetContext);
        return Container(
          margin: const EdgeInsets.all(ExpressiveMetrics.spacingM),
          padding: const EdgeInsets.fromLTRB(
            ExpressiveMetrics.pageHorizontal,
            ExpressiveMetrics.pageHorizontal,
            ExpressiveMetrics.pageHorizontal,
            ExpressiveMetrics.pageHorizontal,
          ),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: ExpressiveMetrics.borderRadiusXL,
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: x.tile,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.lock_rounded,
                      color: scheme.onSurfaceVariant,
                      size: 24,
                    ),
                  ),
                  const SizedBox(height: ExpressiveMetrics.spacingM),
                  Text(
                    sheetContext.l10n.t('Locked'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: x.ink,
                      fontSize: 20,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: ExpressiveMetrics.spacingS),
                  Text(
                    sheetContext.l10n.t('Finish the previous lesson first.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 13,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: ExpressiveMetrics.spacingL),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.primary,
                        foregroundColor: scheme.onPrimary,
                        minimumSize: const Size.fromHeight(
                          ExpressiveMetrics.minTouchTarget,
                        ),
                        shape: const StadiumBorder(),
                        textStyle: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      child: Text(sheetContext.l10n.t('Got it')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final snapshot = widget.snapshot;
    return Stack(
      fit: StackFit.expand,
      children: [
        SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.only(top: 70, bottom: 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PathIntro(
                progress: snapshot.progress,
                completed: snapshot.completed,
                total: snapshot.total,
                showPersonalizationOff: widget.showPersonalizationOff,
                preparingNext: widget.preparingNext,
                onOpenModelPicker: widget.onOpenModelPicker,
              ),
              if (snapshot.inProgress != null &&
                  widget.onStartLesson != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    ExpressiveMetrics.pageHorizontal,
                    ExpressiveMetrics.spacingM,
                    ExpressiveMetrics.pageHorizontal,
                    0,
                  ),
                  child: _ContinueCard(
                    inProgress: snapshot.inProgress!,
                    onContinue: () => widget.onStartLesson!(
                      snapshot.inProgress!.node.node,
                    ),
                  ),
                ),
              if (snapshot.reviewCount > 0 && widget.onStartReview != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    ExpressiveMetrics.pageHorizontal,
                    ExpressiveMetrics.spacingM,
                    ExpressiveMetrics.pageHorizontal,
                    0,
                  ),
                  child: _ReviewCard(
                    snapshot: snapshot,
                    onReview: () => widget.onStartReview!(
                      snapshot.reviewWords,
                      context.l10n.t('Review due'),
                    ),
                  ),
                ),
              if (snapshot.weakWords.isNotEmpty &&
                  widget.onStartReview != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    ExpressiveMetrics.pageHorizontal,
                    ExpressiveMetrics.spacingM,
                    ExpressiveMetrics.pageHorizontal,
                    0,
                  ),
                  child: _WeakWordsCard(
                    words: snapshot.weakWords,
                    onPractice: () => widget.onStartReview!(
                      snapshot.weakWords,
                      context.l10n.t('Weak words'),
                    ),
                  ),
                ),
              if (snapshot.wordsTracked > 0 || snapshot.attempts.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    ExpressiveMetrics.pageHorizontal,
                    ExpressiveMetrics.spacingM,
                    ExpressiveMetrics.pageHorizontal,
                    0,
                  ),
                  child: _WeeklyStatsCard(snapshot: snapshot),
                ),
              if (snapshot.attempts.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    ExpressiveMetrics.pageHorizontal,
                    ExpressiveMetrics.spacingM,
                    ExpressiveMetrics.pageHorizontal,
                    0,
                  ),
                  child: _AttemptHistoryCard(
                    curriculum: widget.curriculum,
                    attempts: snapshot.attempts,
                  ),
                ),
              for (final unit in snapshot.units) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    ExpressiveMetrics.pageHorizontal,
                    ExpressiveMetrics.spacingXL,
                    ExpressiveMetrics.pageHorizontal,
                    0,
                  ),
                  child: _UnitHeader(
                    snapshot: unit,
                    curriculum: widget.curriculum,
                    onSkipToUnit: widget.onSkipToUnit,
                  ),
                ),
                Padding(
                  padding: ExpressiveMetrics.pagePadding,
                  child: PathTrack(
                    nodes: unit.nodes,
                    currentKey: _currentKey,
                    onNodeTap: _openNode,
                  ),
                ),
              ],
              if (snapshot.units.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(ExpressiveMetrics.spacingXL),
                  child: Center(
                    child: Text(
                      context.l10n.t('No learning path available.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 15,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              if (snapshot.isComplete)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    ExpressiveMetrics.pageHorizontal,
                    ExpressiveMetrics.spacingXL,
                    ExpressiveMetrics.pageHorizontal,
                    0,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ExpressiveColors.of(context).tile,
                      borderRadius: ExpressiveMetrics.borderRadiusL,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
                      child: Row(
                        children: [
                          Icon(
                            Icons.emoji_events_rounded,
                            color: scheme.primary,
                            size: 26,
                          ),
                          const SizedBox(width: ExpressiveMetrics.spacingM),
                          Expanded(
                            child: Text(
                              context.l10n.t('All units complete'),
                              style: TextStyle(
                                color: ExpressiveColors.of(context).ink,
                                fontSize: 15,
                                height: 1.3,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        // Keeps scrolled path content from peeking out above or behind the
        // floating top bar.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 56,
          child: IgnorePointer(child: ColoredBox(color: scheme.surface)),
        ),
        // Matches the chat header geometry (368 x 44) so mode switching keeps
        // the bar in place.
        Positioned(
          left: 16,
          right: 16,
          top: 8,
          child: AppTopBar(
            mode: widget.mode,
            onModeChanged: widget.onModeChanged,
            onOpenMenu: widget.onOpenMenu,
            onOpenStreak: widget.onOpenStreak,
            streakCount: widget.streakCount,
          ),
        ),
      ],
    );
  }
}

class _PathIntro extends StatelessWidget {
  const _PathIntro({
    required this.progress,
    required this.completed,
    required this.total,
    required this.showPersonalizationOff,
    required this.preparingNext,
    required this.onOpenModelPicker,
  });

  final double progress;
  final int completed;
  final int total;
  final bool showPersonalizationOff;
  final bool preparingNext;
  final VoidCallback? onOpenModelPicker;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    final l10n = context.l10n;
    return Padding(
      padding: ExpressiveMetrics.pagePadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.t('Your path'),
            style: TextStyle(
              color: x.ink,
              fontSize: 30,
              height: 1.1,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: ExpressiveMetrics.spacingXS),
          Text(
            l10n.t('Kana and short lessons, one step at a time.'),
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 13,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: ExpressiveMetrics.spacingM),
          Row(
            children: [
              Expanded(
                child: WavyProgressIndicator(
                  value: progress,
                  color: scheme.primary,
                  trackColor: scheme.outlineVariant.withValues(alpha: 0.45),
                  height: 12,
                  strokeWidth: 5,
                ),
              ),
              const SizedBox(width: ExpressiveMetrics.spacingM),
              Text(
                '$completed/$total',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: ExpressiveMetrics.spacingXS),
          Text(
            l10n.t('{done} of {total} steps complete', {
              'done': completed,
              'total': total,
            }),
            style: TextStyle(
              color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (showPersonalizationOff) ...[
            const SizedBox(height: ExpressiveMetrics.spacingS),
            Semantics(
              button: true,
              enabled: onOpenModelPicker != null,
              label: l10n.t('Personalization is off'),
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onOpenModelPicker,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: ExpressiveMetrics.minTouchTarget,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: 1,
                    child: _PathChip(
                      leading: Icon(
                        Icons.tune_rounded,
                        size: 14,
                        color: scheme.onSurfaceVariant,
                      ),
                      label: l10n.t('Personalization is off'),
                    ),
                  ),
                ),
              ),
            ),
          ] else if (preparingNext) ...[
            const SizedBox(height: ExpressiveMetrics.spacingS),
            _PathChip(
              leading: _PulsingDot(color: scheme.primary),
              label: l10n.t('Preparing the next lesson'),
            ),
          ],
        ],
      ),
    );
  }
}

/// A quiet status chip below the path progress.
class _PathChip extends StatelessWidget {
  const _PathChip({required this.leading, required this.label});

  final Widget leading;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ExpressiveColors.of(context).tile,
        borderRadius: ExpressiveMetrics.borderRadiusM,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: ExpressiveMetrics.spacingM,
          vertical: ExpressiveMetrics.spacingS,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading,
            const SizedBox(width: ExpressiveMetrics.spacingXS + 2),
            Flexible(
              child: Text(label, style: ExpressiveMetrics.caption(context)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A dot that slowly breathes. Stands still when animations are turned off.
class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.color});

  final Color color;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 14,
      child: Center(
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.55, end: 1).animate(
            CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
          ),
          child: SizedBox.square(
            dimension: 9,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: widget.color,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _formatStudyTime(int seconds) {
  if (seconds < 60) return '${seconds}s';
  final minutes = seconds ~/ 60;
  if (minutes < 60) return '${minutes}m';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '${hours}h' : '${hours}h ${rest}m';
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.inProgress, required this.onContinue});

  final PathInProgress inProgress;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
      decoration: BoxDecoration(
        color: x.tileAlt,
        borderRadius: ExpressiveMetrics.borderRadiusL,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.play_circle_fill_rounded,
                color: scheme.primary,
                size: 22,
              ),
              const SizedBox(width: ExpressiveMetrics.spacingS),
              Expanded(
                child: Text(
                  l10n.t('Continue lesson'),
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Text(
                '${inProgress.step}/${inProgress.total}',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: ExpressiveMetrics.spacingXS),
          Text(
            inProgress.node.node.title,
            style: TextStyle(
              color: x.ink,
              fontSize: 17,
              height: 1.25,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: ExpressiveMetrics.spacingS),
          WavyProgressIndicator(
            value: inProgress.progress,
            color: scheme.primary,
            trackColor: scheme.outlineVariant.withValues(alpha: 0.45),
            height: 8,
            strokeWidth: 4,
          ),
          const SizedBox(height: ExpressiveMetrics.spacingM),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onContinue,
              style: FilledButton.styleFrom(
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                minimumSize: const Size.fromHeight(
                  ExpressiveMetrics.minTouchTarget,
                ),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: Text(l10n.t('Continue')),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.snapshot, required this.onReview});

  final PathSnapshot snapshot;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
      decoration: BoxDecoration(
        color: x.tile,
        borderRadius: ExpressiveMetrics.borderRadiusL,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.refresh_rounded, color: scheme.primary, size: 20),
              const SizedBox(width: ExpressiveMetrics.spacingS),
              Expanded(
                child: Text(
                  l10n.t('Ready to review'),
                  style: TextStyle(
                    color: x.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: ExpressiveMetrics.spacingXS),
          Text(
            l10n.t('{due} due · {weak} weak', {
              'due': snapshot.dueWordCount,
              'weak': snapshot.weakWordCount,
            }),
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: ExpressiveMetrics.spacingM),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onReview,
              style: FilledButton.styleFrom(
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                minimumSize: const Size.fromHeight(
                  ExpressiveMetrics.minTouchTarget,
                ),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: Text(
                l10n.t('Review due ({count})', {
                  'count': snapshot.reviewCount,
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeakWordsCard extends StatelessWidget {
  const _WeakWordsCard({required this.words, required this.onPractice});

  final List<PathWord> words;
  final VoidCallback onPractice;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    final l10n = context.l10n;
    final preview = words.take(3).toList(growable: false);
    return Container(
      padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
      decoration: BoxDecoration(
        color: x.tile,
        borderRadius: ExpressiveMetrics.borderRadiusL,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bolt_rounded, color: x.star, size: 20),
              const SizedBox(width: ExpressiveMetrics.spacingS),
              Expanded(
                child: Text(
                  l10n.t('Weak words'),
                  style: TextStyle(
                    color: x.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '${words.length}',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: ExpressiveMetrics.spacingS),
          for (final word in preview)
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
                        fontSize: 12,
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
              onPressed: onPractice,
              style: FilledButton.styleFrom(
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
                minimumSize: const Size.fromHeight(
                  ExpressiveMetrics.minTouchTarget,
                ),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: Text(l10n.t('Practice weak words')),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeeklyStatsCard extends StatelessWidget {
  const _WeeklyStatsCard({required this.snapshot});

  final PathSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    final l10n = context.l10n;
    final trend = snapshot.accuracyTrend;
    final trendIcon = trend > 0
        ? Icons.trending_up_rounded
        : trend < 0
        ? Icons.trending_down_rounded
        : Icons.trending_flat_rounded;
    final trendColor = trend > 0
        ? x.success
        : trend < 0
        ? x.error
        : scheme.onSurfaceVariant;

    Widget statRow({
      required IconData icon,
      required Color color,
      required String text,
      Widget? trailing,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingS),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: ExpressiveMetrics.spacingS),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: x.ink,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
      decoration: BoxDecoration(
        color: x.tile,
        borderRadius: ExpressiveMetrics.borderRadiusL,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.t('This week'),
            style: TextStyle(
              color: x.ink,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: ExpressiveMetrics.spacingM),
          statRow(
            icon: Icons.star_rounded,
            color: x.star,
            text: l10n.t('{count} words mastered this week', {
              'count': snapshot.wordsMasteredThisWeek,
            }),
          ),
          statRow(
            icon: Icons.track_changes_rounded,
            color: scheme.primary,
            text: l10n.t('{percent}% accuracy', {
              'percent': snapshot.accuracyPercent,
            }),
            trailing: Icon(trendIcon, color: trendColor, size: 18),
          ),
          statRow(
            icon: Icons.timer_outlined,
            color: scheme.primary,
            text: l10n.t('{time} studied', {
              'time': _formatStudyTime(snapshot.studySeconds),
            }),
          ),
          statRow(
            icon: Icons.menu_book_rounded,
            color: scheme.primary,
            text: l10n.t('{mastered} of {total} words mastered', {
              'mastered': snapshot.wordsMastered,
              'total': snapshot.wordsTracked,
            }),
          ),
        ],
      ),
    );
  }
}

class _AttemptHistoryCard extends StatelessWidget {
  const _AttemptHistoryCard({
    required this.curriculum,
    required this.attempts,
  });

  final PathCurriculum curriculum;
  final List<PathLessonAttempt> attempts;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    final l10n = context.l10n;
    final recent = attempts.reversed.take(5).toList(growable: false);
    return Container(
      padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
      decoration: BoxDecoration(
        color: x.tile,
        borderRadius: ExpressiveMetrics.borderRadiusL,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.t('Attempt history'),
            style: TextStyle(
              color: x.ink,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: ExpressiveMetrics.spacingS),
          for (final attempt in recent)
            Padding(
              padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingS),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          curriculum.nodeById(attempt.lessonId)?.title ??
                              attempt.lessonId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: x.ink,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: ExpressiveMetrics.spacingS),
                      Text(
                        '${(attempt.accuracy * 100).round()}%',
                        style: TextStyle(
                          color: scheme.primary,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_formatAttemptDate(attempt.completedAt)} · '
                          '${_formatStudyTime(attempt.durationSeconds)}',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(Icons.star_rounded, color: x.star, size: 14),
                      const SizedBox(width: 2),
                      Text(
                        '${attempt.stars}',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

String _formatAttemptDate(int millis) {
  final date = DateTime.fromMillisecondsSinceEpoch(millis);
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '$day.$month $hour:$minute';
}

class _UnitHeader extends StatefulWidget {
  const _UnitHeader({required this.snapshot, this.curriculum, this.onSkipToUnit});

  final PathUnitSnapshot snapshot;
  final PathCurriculum? curriculum;
  final ValueChanged<PathUnit>? onSkipToUnit;

  @override
  State<_UnitHeader> createState() => _UnitHeaderState();
}

class _UnitHeaderState extends State<_UnitHeader> {
  bool _sheetOpen = false;

  Future<void> _openUnitSheet() async {
    if (_sheetOpen) return;
    Haptics.tap();
    final snapshot = widget.snapshot;
    final unit = snapshot.unit;
    final curriculum = widget.curriculum;
    final onSkipToUnit = widget.onSkipToUnit;
    final unitWords = curriculum != null
        ? [
            for (final node in unit.nodes) ...curriculum.wordsFor(node),
          ]
        : <PathWord>[];

    _sheetOpen = true;
    bool? confirmed;
    try {
      confirmed = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: Colors.transparent,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (sheetContext) {
          final sheetScheme = sheetContext.scheme;
          final sheetX = ExpressiveColors.of(sheetContext);
          return Container(
            margin: const EdgeInsets.all(ExpressiveMetrics.spacingM),
            padding: const EdgeInsets.fromLTRB(
              ExpressiveMetrics.pageHorizontal,
              ExpressiveMetrics.spacingL,
              ExpressiveMetrics.pageHorizontal,
              ExpressiveMetrics.spacingXL,
            ),
            constraints: const BoxConstraints(maxHeight: 520),
            decoration: BoxDecoration(
              color: sheetScheme.surfaceContainerHigh,
              borderRadius: ExpressiveMetrics.borderRadiusXL,
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(
                          bottom: ExpressiveMetrics.spacingM,
                        ),
                        decoration: BoxDecoration(
                          color: sheetScheme.outlineVariant,
                          borderRadius: ExpressiveMetrics.borderRadiusPill,
                        ),
                      ),
                    ),
                    Text(
                      sheetContext.l10n.t('Unit {number}: {title}', {
                        'number': unit.order,
                        'title': unit.title,
                      }),
                      style: TextStyle(
                        color: sheetX.ink,
                        fontSize: 22,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: ExpressiveMetrics.spacingS),
                    Text(
                      unit.subtitle,
                      style: TextStyle(
                        color: sheetScheme.onSurfaceVariant,
                        fontSize: 13,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: ExpressiveMetrics.spacingL),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ExpressiveStatTile(
                            icon: Icons.check_circle_rounded,
                            value: snapshot.completed,
                            label: sheetContext.l10n.t('Completed nodes'),
                            background: sheetX.tile,
                            foreground: sheetX.ink,
                          ),
                        ),
                        const SizedBox(width: ExpressiveMetrics.spacingM),
                        Expanded(
                          child: ExpressiveStatTile(
                            icon: Icons.star_rounded,
                            value: snapshot.total,
                            label: sheetContext.l10n.t('Total nodes'),
                            background: sheetX.tileAlt,
                            foreground: sheetX.ink,
                          ),
                        ),
                      ],
                    ),
                    if (snapshot.totalWords > 0) ...[
                      const SizedBox(height: ExpressiveMetrics.spacingM),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: ExpressiveStatTile(
                              icon: Icons.verified_rounded,
                              value: snapshot.wordsMastered,
                              label: sheetContext.l10n.t('Mastered'),
                              background: sheetX.tile,
                              foreground: sheetX.ink,
                            ),
                          ),
                          const SizedBox(width: ExpressiveMetrics.spacingM),
                          Expanded(
                            child: ExpressiveStatTile(
                              icon: Icons.schedule_rounded,
                              value: snapshot.wordsDue,
                              label: sheetContext.l10n.t('Due'),
                              background: sheetX.tileAlt,
                              foreground: sheetX.ink,
                            ),
                          ),
                          const SizedBox(width: ExpressiveMetrics.spacingM),
                          Expanded(
                            child: ExpressiveStatTile(
                              icon: Icons.bolt_rounded,
                              value: snapshot.wordsWeak,
                              label: sheetContext.l10n.t('Weak'),
                              background: sheetX.tile,
                              foreground: sheetX.ink,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (unitWords.isNotEmpty) ...[
                      const SizedBox(height: ExpressiveMetrics.spacingL),
                      Text(
                        sheetContext.l10n.t('Unit Vocabulary ({count})', {
                          'count': unitWords.length,
                        }),
                        style: TextStyle(
                          color: sheetScheme.onSurfaceVariant,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: ExpressiveMetrics.spacingS),
                      for (final word in unitWords)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: word.writing,
                                        style: TextStyle(
                                          color: sheetX.ink,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (word.reading.isNotEmpty &&
                                          word.reading != word.writing)
                                        TextSpan(
                                          text: '  ${word.reading}',
                                          style: TextStyle(
                                            color:
                                                sheetScheme.onSurfaceVariant,
                                            fontSize: 12,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: ExpressiveMetrics.spacingM),
                              Expanded(
                                child: Text(
                                  word.meaning,
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    color: sheetScheme.onSurfaceVariant,
                                    fontSize: 12,
                                    height: 1.3,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    const SizedBox(height: ExpressiveMetrics.spacingXL),
                    if (!snapshot.isComplete && onSkipToUnit != null)
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () =>
                              Navigator.of(sheetContext).pop(true),
                          style: expressivePrimaryButton(sheetContext),
                          child: Text(sheetContext.l10n.t('Jump to Unit')),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    } finally {
      _sheetOpen = false;
    }
    if (!mounted) return;
    if (confirmed == true && onSkipToUnit != null) {
      onSkipToUnit(unit);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    final unit = widget.snapshot.unit;
    final l10n = context.l10n;
    final unitSheetLabel = l10n.t('Unit {number}: {title}', {
      'number': unit.order,
      'title': unit.title,
    });
    return Semantics(
      button: true,
      label: '$unitSheetLabel, ${widget.snapshot.completed}/${widget.snapshot.total}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openUnitSheet,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: x.tile,
            borderRadius: ExpressiveMetrics.borderRadiusL,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ExpressiveMetrics.spacingL,
              vertical: ExpressiveMetrics.spacingM,
            ),
            child: Row(
              children: [
                ProgressRing(
                  value: widget.snapshot.totalWords > 0
                      ? widget.snapshot.mastery
                      : widget.snapshot.progress,
                  size: 48,
                  strokeWidth: 6,
                  color: scheme.primary,
                  trackColor: scheme.outlineVariant.withValues(alpha: 0.35),
                  child: Text(
                    widget.snapshot.totalWords > 0
                        ? '${(widget.snapshot.mastery * 100).round()}%'
                        : '${widget.snapshot.completed}/${widget.snapshot.total}',
                    style: TextStyle(
                      color: x.ink,
                      fontSize: 10.5,
                      height: 1,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: ExpressiveMetrics.spacingM),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n
                            .t('Unit {number}', {'number': unit.order})
                            .toUpperCase(),
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 10,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        unit.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: x.ink,
                          fontSize: 17,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        unit.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11.5,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (widget.snapshot.totalWords > 0) ...[
                        const SizedBox(height: 3),
                        Text(
                          l10n.t(
                            '{mastered}/{total} mastered · {due} due · {weak} weak',
                            {
                              'mastered': widget.snapshot.wordsMastered,
                              'total': widget.snapshot.totalWords,
                              'due': widget.snapshot.wordsDue,
                              'weak': widget.snapshot.wordsWeak,
                            },
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.85,
                            ),
                            fontSize: 10.5,
                            height: 1.2,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (widget.snapshot.isComplete)
                  Padding(
                    padding: const EdgeInsets.only(
                      left: ExpressiveMetrics.spacingS,
                    ),
                    child: Icon(
                      Icons.check_circle_rounded,
                      color: scheme.primary,
                      size: 22,
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(
                      left: ExpressiveMetrics.spacingS,
                    ),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      color: scheme.onSurfaceVariant,
                      size: 22,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
