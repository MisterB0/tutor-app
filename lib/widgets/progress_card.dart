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

/// Level, today's goal and badges of the language being learned. Takes no room
/// when the learner switched points off.
class ProgressCard extends StatefulWidget {
  const ProgressCard({required this.store, super.key});

  final LocalLearningStore store;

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
    if (days == null) return const SizedBox.shrink();
    final scheme = context.scheme;
    final l10n = context.l10n;
    final total = days.values.fold(0, (sum, xp) => sum + xp);
    final today = days[streakDayKey(DateTime.now())] ?? 0;
    final level = levelFor(total);
    final next = levelStart(level + 1);
    final earned = earnedBadges(
      xpPerDay: days.values,
      longestStreak: _longestStreak,
      goal: _goal,
    );
    final ink = scheme.onPrimaryContainer;
    Widget bar(double value) => ClipRRect(
      borderRadius: ExpressiveMetrics.borderRadiusPill,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 700),
        curve: Curves.easeInOutCubicEmphasized,
        builder: (context, shown, _) => LinearProgressIndicator(
          value: shown,
          minHeight: 10,
          color: scheme.primary,
          backgroundColor: scheme.surface,
        ),
      ),
    );
    Widget line(String left, String right) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              left,
              style: TextStyle(color: ink, fontWeight: FontWeight.w800),
            ),
          ),
          Text(
            right,
            style: TextStyle(color: ink, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: ExpressiveMetrics.borderRadiusXL,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.t('Level {number}', {'number': level}),
            style: TextStyle(
              color: ink,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          line('$total XP', '$next XP'),
          bar((total - levelStart(level)) / (next - levelStart(level))),
          const SizedBox(height: ExpressiveMetrics.spacingL),
          line(l10n.t('Daily goal'), '$today / $_goal XP'),
          bar(today / _goal),
          const SizedBox(height: ExpressiveMetrics.spacingS),
          Wrap(
            spacing: ExpressiveMetrics.spacingS,
            children: [
              for (final goal in dailyGoals)
                ChoiceChip(
                  label: Text('$goal'),
                  selected: goal == _goal,
                  onSelected: (_) => unawaited(_setGoal(goal)),
                ),
            ],
          ),
          const SizedBox(height: ExpressiveMetrics.spacingM),
          Wrap(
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
        ],
      ),
    );
  }
}
