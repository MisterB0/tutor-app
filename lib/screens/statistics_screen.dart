// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../path/path_models.dart';
import '../path/path_progress.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/edge_bleed.dart';
import '../data/local_learning_store.dart';
import '../widgets/progress_card.dart';

/// What has been learned on the path so far, opened from the menu.
class StatisticsScreen extends StatelessWidget {
  const StatisticsScreen({
    required this.curriculum,
    required this.snapshot,
    required this.onClose,
    this.store,
    super.key,
  });

  /// For points, goal and badges; null until storage is open.
  final LocalLearningStore? store;

  /// Both null until the path has been loaded.
  final PathCurriculum? curriculum;
  final PathSnapshot? snapshot;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final curriculum = this.curriculum;
    final snapshot = this.snapshot;
    final store = this.store;
    return Stack(
      // The page runs on beyond its own size.
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        if (curriculum != null && snapshot != null)
          EdgeBleed(
            top: true,
            builder: (context, bottom) => ListView(
              padding: EdgeInsets.fromLTRB(
                ExpressiveMetrics.pageHorizontal,
                AppTopBar.pageInset + ScreenEdges.of(context).top,
                ExpressiveMetrics.pageHorizontal,
                ExpressiveMetrics.spacingXL + bottom,
              ),
              children: [
                if (store != null)
                  ProgressCard(store: store, stats: _stats(l10n, snapshot)),
                if (snapshot.attempts.isNotEmpty) ...[
                  const SizedBox(height: ExpressiveMetrics.spacingM),
                  _AttemptHistoryCard(
                    curriculum: curriculum,
                    attempts: snapshot.attempts,
                  ),
                ],
              ],
            ),
          ),
        const EdgeTopFade(),
        PageTitleBar(
          title: l10n.t('Statistics'),
          closeLabel: l10n.t('Close'),
          onClose: onClose,
        ),
      ],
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

List<Stat> _stats(AppLocalizations l10n, PathSnapshot snapshot) => [
  (
    icon: Icons.star_rounded,
    value: '${snapshot.wordsMasteredThisWeek}',
    label: l10n.t('words this week'),
  ),
  (
    icon: snapshot.accuracyTrend > 0
        ? Icons.trending_up_rounded
        : snapshot.accuracyTrend < 0
        ? Icons.trending_down_rounded
        : Icons.track_changes_rounded,
    value: '${snapshot.accuracyPercent}%',
    label: l10n.t('accuracy'),
  ),
  (
    icon: Icons.timer_outlined,
    value: _formatStudyTime(snapshot.studySeconds),
    label: l10n.t('studied'),
  ),
  (
    icon: Icons.menu_book_rounded,
    value: '${snapshot.wordsMastered}/${snapshot.wordsTracked}',
    label: l10n.t('words mastered'),
  ),
];

class _AttemptHistoryCard extends StatelessWidget {
  const _AttemptHistoryCard({required this.curriculum, required this.attempts});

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
              padding: const EdgeInsets.only(
                bottom: ExpressiveMetrics.spacingS,
              ),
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
