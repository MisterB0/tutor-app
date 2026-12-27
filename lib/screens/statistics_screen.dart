// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../path/path_models.dart';
import '../path/path_progress.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../widgets/app_top_bar.dart';

/// What has been learned on the path so far, opened from the menu.
class StatisticsScreen extends StatelessWidget {
  const StatisticsScreen({
    required this.curriculum,
    required this.snapshot,
    required this.onClose,
    this.progress,
    super.key,
  });

  /// Level and badges, shown first.
  final Widget? progress;

  /// Both null until the path has been loaded.
  final PathCurriculum? curriculum;
  final PathSnapshot? snapshot;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final curriculum = this.curriculum;
    final snapshot = this.snapshot;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (curriculum != null && snapshot != null)
          ListView(
            padding: const EdgeInsets.fromLTRB(
              ExpressiveMetrics.pageHorizontal,
              AppTopBar.pageInset,
              ExpressiveMetrics.pageHorizontal,
              ExpressiveMetrics.spacingXL,
            ),
            children: [
              if (progress case final progress?) ...[
                progress,
                const SizedBox(height: ExpressiveMetrics.spacingM),
              ],
              _WeeklyStatsCard(snapshot: snapshot),
              if (snapshot.attempts.isNotEmpty) ...[
                const SizedBox(height: ExpressiveMetrics.spacingM),
                _AttemptHistoryCard(
                  curriculum: curriculum,
                  attempts: snapshot.attempts,
                ),
              ],
            ],
          ),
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
