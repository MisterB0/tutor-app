import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../data/local_learning_store.dart';
import '../l10n/app_localizations.dart';
import '../study/progress.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/streak_stats.dart';

/// What a finished lesson brought: the points count up, the daily goal fills
/// from where it was, and the card lights up once. Also says how many
/// exercises the model wrote. With points switched off only that is left.
///
/// Show it after the points were stored.
class XpEarnedCard extends StatefulWidget {
  const XpEarnedCard({
    required this.store,
    required this.earned,
    this.aiExercises = 0,
    super.key,
  });

  final LocalLearningStore store;
  final int earned;
  final int aiExercises;

  @override
  State<XpEarnedCard> createState() => _XpEarnedCardState();
}

class _XpEarnedCardState extends State<XpEarnedCard>
    with SingleTickerProviderStateMixin {
  late final _run = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  bool _loaded = false;
  bool _points = false;
  int _today = 0;
  int _total = 0;
  int _goal = defaultDailyGoal;

  @override
  void initState() {
    super.initState();
    // Not before the first frame: loading ends with a look at the context.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_load()));
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final store = widget.store;
    try {
      if (await store.getSetting('gamification') != 'false') {
        final days = await store.xpDays();
        _goal =
            int.tryParse(await store.getSetting('daily_goal') ?? '') ??
            defaultDailyGoal;
        _today = days[streakDayKey(DateTime.now())] ?? 0;
        _total = days.values.fold(0, (sum, xp) => sum + xp);
        _points = true;
      }
    } catch (_) {
      // The result is complete without the points.
    }
    if (!mounted) return;
    setState(() => _loaded = true);
    if (MediaQuery.disableAnimationsOf(context)) {
      _run.value = 1;
    } else {
      unawaited(_run.forward());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded || !_points && widget.aiExercises == 0) {
      return const SizedBox.shrink();
    }
    final scheme = context.scheme;
    final x = context.x;
    final l10n = context.l10n;
    final before = math.max(0, _today - widget.earned);
    final level = levelFor(_total);
    final levelUp = level > levelFor(math.max(0, _total - widget.earned));
    final reached = before < _goal && _today >= _goal;

    Widget note(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: ExpressiveMetrics.spacingM),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: scheme.primary),
          const SizedBox(width: ExpressiveMetrics.spacingS),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                color: x.ink,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingXXL),
      child: AnimatedBuilder(
        animation: _run,
        builder: (context, _) {
          double part(double from, double to, Curve curve) =>
              Interval(from, to, curve: curve).transform(_run.value);
          final enter = part(0, 0.35, Curves.easeOutBack);
          final count = part(0.1, 0.75, Curves.easeOutCubic);
          // Lights up while the points count, then stays as a faint shine.
          final light = part(0.1, 1, Curves.linear);
          final glow = 0.4 * math.sin(math.pi * light) + 0.2 * light;
          return Opacity(
            opacity: part(0, 0.2, Curves.easeOut),
            child: Transform.scale(
              scale: 0.9 + 0.1 * enter,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(ExpressiveMetrics.pageHorizontal),
                decoration: BoxDecoration(
                  color: x.tile,
                  borderRadius: ExpressiveMetrics.borderRadiusXL,
                  boxShadow: [
                    BoxShadow(
                      color: x.accent.withValues(alpha: glow),
                      blurRadius: 24,
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    if (_points) ...[
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '+${(widget.earned * count).round()} XP',
                          semanticsLabel: '+${widget.earned} XP',
                          style: TextStyle(
                            color: scheme.primary,
                            fontSize: 48,
                            height: 1.1,
                            fontWeight: FontWeight.w900,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(height: ExpressiveMetrics.spacingM),
                      ExcludeSemantics(
                        child: LinearProgressIndicator(
                          value:
                              ((before + (_today - before) * count) / _goal)
                                  .clamp(0.0, 1.0),
                          minHeight: 12,
                          borderRadius: BorderRadius.circular(6),
                          color: scheme.primary,
                          backgroundColor: scheme.surface,
                        ),
                      ),
                      const SizedBox(height: ExpressiveMetrics.spacingS),
                      Text(
                        '${l10n.t('Daily goal')}: ${l10n.t('{xp} of {goal} XP', {'xp': _today, 'goal': _goal})}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (reached)
                        note(
                          Icons.check_circle_rounded,
                          l10n.t('Daily goal reached'),
                        ),
                      if (levelUp)
                        note(
                          Icons.workspace_premium_rounded,
                          l10n.t('Level {number} reached', {'number': level}),
                        ),
                    ],
                    if (widget.aiExercises > 0)
                      note(
                        Icons.auto_awesome_rounded,
                        l10n.t('Exercises the AI wrote for you: {count}', {
                          'count': widget.aiExercises,
                        }),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
