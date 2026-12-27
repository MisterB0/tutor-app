import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart' hide Badge;

import '../data/local_learning_store.dart';
import '../l10n/app_localizations.dart';
import '../study/progress.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/haptics.dart';
import '../util/streak_stats.dart';
import 'magnetic_slider.dart';
import 'week_chart.dart';

/// One number with what it stands for, shown large.
typedef Stat = ({IconData icon, String value, String label});

/// The statistics at a glance: today's XP, the week against the daily goal,
/// the goal itself, level and badges, then [stats]. With points switched off
/// only [stats] are left.
class ProgressCard extends StatefulWidget {
  const ProgressCard({required this.store, this.stats = const [], super.key});

  final LocalLearningStore store;
  final List<Stat> stats;

  @override
  State<ProgressCard> createState() => _ProgressCardState();
}

class _ProgressCardState extends State<ProgressCard> {
  Map<String, int>? _days;
  int _longestStreak = 0;
  int _goal = defaultDailyGoal;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final store = widget.store;
    if (await store.getSetting('gamification') == 'false') return;
    final days = await store.xpDays();
    final learned = await store.learningDayKeys();
    final goal = int.tryParse(await store.getSetting('daily_goal') ?? '');
    if (!mounted) return;
    setState(() {
      _days = days;
      _longestStreak = computeStreakStats(learned, DateTime.now()).longest;
      _goal = goal ?? defaultDailyGoal;
    });
  }

  Future<void> _setGoal(int goal) async {
    Haptics.select();
    setState(() => _goal = goal);
    await widget.store.setSetting('daily_goal', '$goal');
  }

  static const _badges = <Badge, (IconData, String)>{
    Badge.firstSteps: (Icons.flag_rounded, 'First steps'),
    Badge.weekStreak: (Icons.local_fire_department_rounded, '7 days in a row'),
    Badge.monthStreak: (Icons.whatshot_rounded, '30 days in a row'),
    Badge.hundred: (Icons.star_rounded, '100 XP'),
    Badge.thousand: (Icons.workspace_premium_rounded, '1000 XP'),
    Badge.goalTen: (Icons.track_changes_rounded, 'Daily goal 10 times'),
  };

  @override
  Widget build(BuildContext context) {
    final days = _days;
    final scheme = context.scheme;
    final l10n = context.l10n;
    final ink = scheme.onPrimaryContainer;
    final children = <Widget>[];
    if (days != null) {
      final total = days.values.fold(0, (sum, xp) => sum + xp);
      final now = DateTime.now();
      final week = [
        for (var back = 6; back >= 0; back--)
          DateTime(now.year, now.month, now.day - back),
      ];
      final today = days[streakDayKey(now)] ?? 0;
      final level = levelFor(total);
      final next = levelStart(level + 1);
      final earned = earnedBadges(
        xpPerDay: days.values,
        longestStreak: _longestStreak,
        goal: _goal,
      );
      final stop = dailyGoals.indexOf(_goal);
      children.addAll([
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: FittedBox(
                alignment: Alignment.bottomLeft,
                fit: BoxFit.scaleDown,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: today.toDouble()),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 700),
                  curve: Curves.easeInOutCubicEmphasized,
                  builder: (context, shown, _) => Text.rich(
                    TextSpan(
                      text: '${shown.round()}',
                      style: const TextStyle(
                        fontSize: 88,
                        height: 1,
                        fontWeight: FontWeight.w900,
                      ),
                      children: [
                        TextSpan(
                          text: ' / $_goal XP',
                          style: const TextStyle(fontSize: 22),
                        ),
                      ],
                    ),
                    style: TextStyle(color: ink),
                  ),
                ),
              ),
            ),
            const SizedBox(width: ExpressiveMetrics.spacingM),
            // The level in its own shape, filling towards the next one.
            SizedBox(
              width: 84,
              height: 84,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value:
                        (total - levelStart(level)) /
                        (next - levelStart(level)),
                    strokeWidth: 8,
                    strokeCap: StrokeCap.round,
                    color: scheme.primary,
                    backgroundColor: scheme.surface,
                  ),
                  Center(
                    child: Text(
                      '$level',
                      semanticsLabel: l10n.t('Level {number}', {
                        'number': level,
                      }),
                      style: TextStyle(
                        color: ink,
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: ExpressiveMetrics.spacingL),
        WeekChart(
          days: [
            for (final day in week)
              (day: day, xp: days[streakDayKey(day)] ?? 0),
          ],
          goal: _goal,
        ),
        const SizedBox(height: ExpressiveMetrics.spacingL),
        Text(
          l10n.t('Daily goal'),
          style: TextStyle(
            color: ink,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: ExpressiveMetrics.spacingS),
        MagneticSlider(
          semanticLabel: l10n.t('Daily goal'),
          labels: [for (final goal in dailyGoals) '$goal'],
          index: stop < 0 ? dailyGoals.indexOf(defaultDailyGoal) : stop,
          onChanged: (index) => unawaited(_setGoal(dailyGoals[index])),
        ),
        const SizedBox(height: ExpressiveMetrics.spacingL),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: ExpressiveMetrics.spacingS,
          runSpacing: ExpressiveMetrics.spacingS,
          children: [
            for (final MapEntry(key: badge, value: (icon, name))
                in _badges.entries)
              Tooltip(
                message: l10n.t(name),
                triggerMode: TooltipTriggerMode.tap,
                child: Container(
                  width: 44,
                  height: 44,
                  // Earned ones are round and filled, the others squared off.
                  decoration: BoxDecoration(
                    color: earned.contains(badge)
                        ? scheme.primary
                        : scheme.surface,
                    borderRadius: BorderRadius.circular(
                      earned.contains(badge) ? 22 : 12,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: 22,
                    color: earned.contains(badge)
                        ? scheme.onPrimary
                        : scheme.outline,
                  ),
                ),
              ),
          ],
        ),
      ]);
    }
    if (widget.stats.isNotEmpty) {
      if (children.isNotEmpty) {
        children.add(const SizedBox(height: ExpressiveMetrics.spacingL));
      }
      children.add(_StatGrid(widget.stats));
    }
    if (children.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: ExpressiveMetrics.borderRadiusXL,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// Two numbers side by side, each tile with its corner rounded further.
class _StatGrid extends StatelessWidget {
  const _StatGrid(this.stats);

  final List<Stat> stats;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    Widget tile(int i) {
      final stat = stats[i];
      Radius corner(bool outer) => Radius.circular(outer ? 40 : 16);
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(ExpressiveMetrics.spacingM),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.only(
              topLeft: corner(i % 4 == 0),
              topRight: corner(i % 4 == 1),
              bottomLeft: corner(i % 4 == 2),
              bottomRight: corner(i % 4 == 3),
            ),
          ),
          child: Column(
            children: [
              Icon(stat.icon, color: scheme.primary, size: 20),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  stat.value,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Text(
                stat.label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        for (var i = 0; i < stats.length; i += 2) ...[
          if (i > 0) const SizedBox(height: ExpressiveMetrics.spacingS),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                tile(i),
                if (i + 1 < stats.length) ...[
                  const SizedBox(width: ExpressiveMetrics.spacingS),
                  tile(i + 1),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
