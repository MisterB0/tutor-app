// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The XP of the last seven days as pill bars against the daily goal. The goal
/// line moves with the goal.
class WeekChart extends StatelessWidget {
  const WeekChart({required this.days, required this.goal, super.key});

  /// Oldest first, today last.
  final List<({DateTime day, int xp})> days;
  final int goal;

  static const double _plot = 168;
  static const double _labels = 24;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final weekdays = MaterialLocalizations.of(context).narrowWeekdays;
    var top = goal;
    for (final day in days) {
      if (day.xp > top) top = day.xp;
    }
    // Room for the number over the highest bar.
    final scale = (_plot - 22) / top;
    final duration = still ? Duration.zero : const Duration(milliseconds: 650);
    const curve = Curves.easeInOutCubicEmphasized;
    return Semantics(
      label: [
        for (final day in days) '${weekdays[day.day.weekday % 7]} ${day.xp} XP',
      ].join(', '),
      excludeSemantics: true,
      child: SizedBox(
        height: _plot + _labels,
        child: Stack(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, day) in days.indexed)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: TweenAnimationBuilder<double>(
                        // An empty day is still a dot.
                        tween: Tween(
                          begin: 14,
                          end: (day.xp * scale).clamp(14.0, _plot),
                        ),
                        duration: still
                            ? Duration.zero
                            : Duration(milliseconds: 500 + i * 70),
                        curve: Curves.easeOutBack,
                        builder: (context, height, _) => Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (day.xp > 0)
                              Text(
                                '${day.xp}',
                                style: TextStyle(
                                  color: scheme.onPrimaryContainer,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            const SizedBox(height: 4),
                            AnimatedContainer(
                              duration: duration,
                              curve: curve,
                              height: height.clamp(0.0, _plot - 22),
                              decoration: BoxDecoration(
                                // Full colour once the goal is met, paler on
                                // the way there. Only an empty day is blank.
                                gradient: day.xp > 0
                                    ? LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          for (final color in [
                                            context.x.accent,
                                            scheme.primary,
                                          ])
                                            day.xp >= goal
                                                ? color
                                                : Color.lerp(
                                                    scheme.primaryContainer,
                                                    color,
                                                    0.55,
                                                  )!,
                                        ],
                                      )
                                    : null,
                                color: day.xp > 0 ? null : scheme.surface,
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  if (i == days.length - 1 && day.xp > 0)
                                    BoxShadow(
                                      color: context.x.accent.withValues(
                                        alpha: day.xp >= goal ? 0.7 : 0.35,
                                      ),
                                      blurRadius: 16,
                                    ),
                                ],
                              ),
                            ),
                            SizedBox(
                              height: _labels,
                              child: Center(
                                child: Text(
                                  weekdays[day.day.weekday % 7],
                                  style: TextStyle(
                                    color: scheme.onPrimaryContainer,
                                    fontSize: 13,
                                    fontWeight: i == days.length - 1
                                        ? FontWeight.w900
                                        : FontWeight.w600,
                                  ),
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
            AnimatedPositioned(
              duration: duration,
              curve: curve,
              left: 0,
              right: 0,
              bottom: _labels + goal * scale - 1,
              height: 2,
              child: ColoredBox(
                color: scheme.onPrimaryContainer.withValues(alpha: 0.55),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
