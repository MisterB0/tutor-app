// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../path/curriculum.dart';
import '../path/path_models.dart';
import '../path/path_progress.dart';
import '../path/path_settings.dart';
import '../theme/app_theme.dart';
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
    this.onSkipToUnit,
    this.streakCount,
    this.showPersonalizationOff = false,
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
  final ValueChanged<PathUnit>? onSkipToUnit;
  final int? streakCount;

  /// Shown as a subtle chip when no local model is installed.
  final bool showPersonalizationOff;
  final VoidCallback? onOpenModelPicker;

  @override
  State<PathScreen> createState() => _PathScreenState();
}

class _PathScreenState extends State<PathScreen> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _currentKey = GlobalKey();
  bool _scrolledToCurrent = false;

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
    if (snapshot.isLocked) {
      Haptics.tap();
      await _showLockedSheet();
      return;
    }
    Haptics.tap();
    if (snapshot.node.isKana) {
      widget.onStartKana(snapshot.node);
    } else {
      await _showLessonPreview(snapshot.node);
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
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 22),
          constraints: const BoxConstraints(maxHeight: 560),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: const BorderRadius.all(Radius.circular(28)),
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
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: scheme.outlineVariant,
                        borderRadius: const BorderRadius.all(
                          Radius.circular(2),
                        ),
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
                      padding: const EdgeInsets.only(top: 4),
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
                    const SizedBox(height: 16),
                    Text(
                      sheetContext.l10n.t('Words'),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 6),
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
                                    if (word.reading != word.writing)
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
                            const SizedBox(width: 10),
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
                    const SizedBox(height: 14),
                    Text(
                      sheetContext.l10n.t('Grammar'),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (final point in grammar)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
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
                  const SizedBox(height: 18),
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
                            : widget.snapshot.snapshotFor(node.id)?.isDone == true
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
      builder: (sheetContext) {
        final scheme = sheetContext.scheme;
        final x = ExpressiveColors.of(sheetContext);
        return Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: const BorderRadius.all(Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: x.tile, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.lock_rounded,
                    color: scheme.onSurfaceVariant,
                    size: 24,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  sheetContext.l10n.t('Locked'),
                  style: TextStyle(
                    color: x.ink,
                    fontSize: 20,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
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
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.primary,
                      foregroundColor: scheme.onPrimary,
                      minimumSize: const Size.fromHeight(48),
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
          padding: const EdgeInsets.only(top: 64, bottom: 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PathIntro(
                progress: snapshot.progress,
                completed: snapshot.completed,
                total: snapshot.total,
                showPersonalizationOff: widget.showPersonalizationOff,
                onOpenModelPicker: widget.onOpenModelPicker,
              ),
              for (final unit in snapshot.units) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
                  child: _UnitHeader(snapshot: unit, curriculum: widget.curriculum, onSkipToUnit: widget.onSkipToUnit),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: PathTrack(
                    nodes: unit.nodes,
                    currentKey: _currentKey,
                    onNodeTap: _openNode,
                  ),
                ),
              ],
              if (snapshot.units.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      context.l10n.t('No learning path available.'),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              if (snapshot.isComplete)
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 26, 22, 0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ExpressiveColors.of(context).tile,
                      borderRadius: const BorderRadius.all(Radius.circular(22)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Row(
                        children: [
                          Icon(
                            Icons.emoji_events_rounded,
                            color: scheme.primary,
                            size: 26,
                          ),
                          const SizedBox(width: 12),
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
        Positioned(
          left: 16,
          right: 16,
          top: 8,
          height: 38,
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
    required this.onOpenModelPicker,
  });

  final double progress;
  final int completed;
  final int total;
  final bool showPersonalizationOff;
  final VoidCallback? onOpenModelPicker;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.t('Your path'),
            style: TextStyle(
              color: x.ink,
              fontSize: 30,
              height: 1.1,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.l10n.t('Kana and short lessons, one step at a time.'),
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 13,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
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
              const SizedBox(width: 10),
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
          const SizedBox(height: 4),
          Text(
            context.l10n.t('{done} of {total} steps complete', {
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
            const SizedBox(height: 10),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onOpenModelPicker,
              child: Semantics(
                button: true,
                label: context.l10n.t('Personalization is off'),
                excludeSemantics: true,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: x.tile,
                    borderRadius: const BorderRadius.all(Radius.circular(14)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_awesome_outlined,
                          size: 14,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          context.l10n.t('Personalization is off'),
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _UnitHeader extends StatelessWidget {
  const _UnitHeader({required this.snapshot, this.curriculum, this.onSkipToUnit});

  final PathUnitSnapshot snapshot;
  final PathCurriculum? curriculum;
  final ValueChanged<PathUnit>? onSkipToUnit;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    final unit = snapshot.unit;
    return GestureDetector(
      onTap: () async {
        Haptics.tap();
        final unitWords = curriculum != null
            ? [
                for (final node in unit.nodes)
                  ...curriculum!.wordsFor(node),
              ]
            : <PathWord>[];
        final confirmed = await showModalBottomSheet<bool>(
          context: context,
          backgroundColor: Colors.transparent,
          isScrollControlled: true,
          builder: (sheetContext) {
            final sheetScheme = sheetContext.scheme;
            final sheetX = ExpressiveColors.of(sheetContext);
            return Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
              constraints: const BoxConstraints(maxHeight: 520),
              decoration: BoxDecoration(
                color: sheetScheme.surfaceContainerHigh,
                borderRadius: const BorderRadius.all(Radius.circular(28)),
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
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: sheetScheme.outlineVariant,
                            borderRadius: const BorderRadius.all(Radius.circular(2)),
                          ),
                        ),
                      ),
                      Text(
                        sheetContext.l10n.t('Unit {number}: {title}', {'number': unit.order, 'title': unit.title}),
                        style: TextStyle(color: sheetX.ink, fontSize: 22, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        unit.subtitle,
                        style: TextStyle(color: sheetScheme.onSurfaceVariant, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 18),
                      Row(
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
                          const SizedBox(width: 12),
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
                      if (unitWords.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          sheetContext.l10n.t('Unit Vocabulary ({count})', {'count': unitWords.length}),
                          style: TextStyle(color: sheetScheme.onSurfaceVariant, fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        for (final word in unitWords)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Text(word.writing, style: TextStyle(color: sheetX.ink, fontSize: 15, fontWeight: FontWeight.w700)),
                                const SizedBox(width: 10),
                                Text(word.reading, style: TextStyle(color: sheetScheme.onSurfaceVariant, fontSize: 12)),
                                const Spacer(),
                                Text(word.meaning, style: TextStyle(color: sheetScheme.onSurfaceVariant, fontSize: 12, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                      ],
                      const SizedBox(height: 24),
                      if (!snapshot.isComplete && onSkipToUnit != null)
                        FilledButton(
                          onPressed: () => Navigator.of(sheetContext).pop(true),
                          style: expressivePrimaryButton(sheetContext),
                          child: Text(sheetContext.l10n.t('Jump to Unit')),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
        if (confirmed == true && onSkipToUnit != null) {
          onSkipToUnit!(unit);
        }
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: x.tile,
          borderRadius: const BorderRadius.all(Radius.circular(22)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              ProgressRing(
                value: snapshot.progress,
                size: 48,
                strokeWidth: 6,
                color: scheme.primary,
                trackColor: scheme.outlineVariant.withValues(alpha: 0.35),
                child: Text(
                  '${snapshot.completed}/${snapshot.total}',
                  style: TextStyle(
                    color: x.ink,
                    fontSize: 10.5,
                    height: 1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n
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
                  ],
                ),
              ),
              if (snapshot.isComplete)
                Icon(Icons.check_circle_rounded, color: scheme.primary, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}
